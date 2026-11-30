package vn.thoxay.service;

import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import vn.thoxay.dto.*;
import vn.thoxay.entity.*;
import vn.thoxay.repository.JobRepository;
import vn.thoxay.security.CurrentUser;
import java.util.List;
import java.util.Comparator;

@Service @RequiredArgsConstructor
public class JobService {
    private final JobRepository jobs;
    private final CurrentUser current;
    private final vn.thoxay.repository.JobApplicationRepository applications;
    private final java.time.Clock clock;
    private final NotificationService notifications;
    private final jakarta.persistence.EntityManager em;
    private final vn.thoxay.crew.CrewBatchRepository crewBatches;

    @Transactional
    public JobResponse stopRecruiting(Long id) {
        Job job = jobs.findLockedById(id).orElseThrow(() -> new vn.thoxay.exception.ApiException(
            org.springframework.http.HttpStatus.NOT_FOUND, "Công trình không tồn tại"));
        current.requireOwner(job.getContractor().getId(), Role.ROLE_CONTRACTOR);
        if (job.isRecruitmentClosed()) return JobResponse.of(job, null);
        if (job.getStatus() != JobStatus.OPEN && job.getStatus() != JobStatus.IN_PROGRESS)
            throw new vn.thoxay.exception.ApiException(org.springframework.http.HttpStatus.CONFLICT, "Công trình đã kết thúc");
        job.setRecruitmentClosed(true);
        if (applications.countByJobIdAndStatus(id, ApplicationStatus.ACCEPTED) > 0)
            job.setStatus(JobStatus.IN_PROGRESS);
        for (var application : applications.findByJobIdOrderByAppliedAtDesc(id)) {
            if (application.getStatus() != ApplicationStatus.PENDING) continue;
            application.setStatus(ApplicationStatus.REJECTED);
            notifications.create(application.getWorker(), job, "recruitment-closed:" + application.getId(),
                "APPLICATION_REJECTED", "Công trình đã dừng tuyển",
                "Chủ thầu đã dừng tuyển cho công trình: " + job.getTitle() + ". Bạn có thể tìm công trình khác.");
        }
        for (var batch : crewBatches.findByJobIdOrderByIdDesc(id))
            if ("PENDING".equals(batch.getStatus())) batch.setStatus("REJECTED");
        return JobResponse.of(job, null);
    }

    @Transactional
    public JobResponse create(JobRequest request) {
        User contractor = current.require(Role.ROLE_CONTRACTOR);
        em.refresh(contractor, jakarta.persistence.LockModeType.PESSIMISTIC_WRITE);
        if (!contractor.isActive()) throw new vn.thoxay.exception.AccountLockedException();
        if (contractor.getRole() != Role.ROLE_CONTRACTOR) throw new org.springframework.security.access.AccessDeniedException("Vai trò đã thay đổi");
        current.requireVerifiedAccount(contractor);
        if (request.startsOn() == null || request.endsOn() == null)
            throw new vn.thoxay.exception.ApiException(org.springframework.http.HttpStatus.BAD_REQUEST,"Công trình mới cần đủ ngày bắt đầu và kết thúc");
        validateDates(request);
        Job job = new Job(); job.setAttendanceRequired(true); job.setContractor(contractor); job.setTitle(request.title().trim());
        job.setDescription(request.description()); job.setJobType(request.jobType());
        job.setSalaryPerDay(request.salaryPerDay()); job.setAddress(request.address().trim());
        job.setLatitude(request.latitude()); job.setLongitude(request.longitude());
        job.setRequiredWorkers(request.requiredWorkers());
        setStaffing(job, request);
        job.setStartsOn(request.startsOn()); job.setEndsOn(request.endsOn());
        return JobResponse.of(jobs.save(job), null);
    }
    @Transactional
    public JobResponse update(Long id,JobRequest request) {
        var job=jobs.findLockedById(id).orElseThrow(() -> new vn.thoxay.exception.ApiException(org.springframework.http.HttpStatus.NOT_FOUND,"Công trình không tồn tại"));
        current.requireOwner(job.getContractor().getId(),Role.ROLE_CONTRACTOR);
        if(job.isRecruitmentClosed() || (job.getStatus()!=JobStatus.OPEN && job.getStatus()!=JobStatus.IN_PROGRESS))
            throw new vn.thoxay.exception.ApiException(org.springframework.http.HttpStatus.CONFLICT,"Công trình đã dừng tuyển hoặc kết thúc, không thể chỉnh sửa");
        long accepted = applications.countByJobIdAndStatus(id,ApplicationStatus.ACCEPTED);
        if(accepted > 0 || job.getStatus()==JobStatus.IN_PROGRESS) {
            if(!sameWorkTerms(job,request))
                throw new vn.thoxay.exception.ApiException(org.springframework.http.HttpStatus.CONFLICT,"Công trình đã nhận thợ. Chỉ được điều chỉnh số lượng; giữ nguyên lương, lịch và nội dung đã cam kết");
            if(request.requiredWorkers() < accepted)
                throw new vn.thoxay.exception.ApiException(org.springframework.http.HttpStatus.CONFLICT,"Đã nhận "+accepted+" thợ. Tổng số cần tuyển phải ít nhất "+accepted+" người");
            job.setJobType(request.jobType()); job.setRequiredWorkers(request.requiredWorkers()); setStaffing(job,request);
            if(accepted > 0 && request.requiredWorkers()==accepted) job.setStatus(JobStatus.IN_PROGRESS);
            // Staffing does not change an accepted worker's individual terms or consent version.
            return JobResponse.of(job,null);
        }
        validateDates(request);
        job.setTitle(request.title().trim()); job.setDescription(request.description()); job.setJobType(request.jobType());
        job.setSalaryPerDay(request.salaryPerDay()); job.setAddress(request.address().trim());
        job.setLatitude(request.latitude()); job.setLongitude(request.longitude()); job.setRequiredWorkers(request.requiredWorkers());
        setStaffing(job, request);
        job.setStartsOn(request.startsOn()); job.setEndsOn(request.endsOn()); job.setTermsVersion(job.getTermsVersion()+1);
        for(var a:applications.findByJobIdOrderByAppliedAtDesc(id)) if(a.getStatus()==ApplicationStatus.PENDING)
            notifications.create(a.getWorker(),job,"terms:"+a.getId()+":"+job.getTermsVersion(),"JOB_TERMS_CHANGED","Điều khoản công trình đã đổi","Mở đơn ứng tuyển và xác nhận lại điều khoản trước khi được duyệt.");
        return JobResponse.of(job,null);
    }
    @Transactional(readOnly=true)
    public JobResponse detail(Long id) {
        var user=current.get(); var job=jobs.findById(id).orElseThrow(() -> new vn.thoxay.exception.ApiException(org.springframework.http.HttpStatus.NOT_FOUND,"Công trình không tồn tại"));
        if(!job.getContractor().isActive()) throw new vn.thoxay.exception.ApiException(org.springframework.http.HttpStatus.NOT_FOUND,"Công trình không tồn tại");
        boolean contact=user.getId().equals(job.getContractor().getId()) || applications.existsByJobIdAndWorkerIdAndStatus(id,user.getId(),ApplicationStatus.ACCEPTED);
        return JobResponse.of(job,null,contact);
    }
    private void validateDates(JobRequest request) {
        var from=request.startsOn(); var to=request.endsOn();
        if((from==null)!=(to==null) || (from!=null&&(to.isBefore(from)||java.time.temporal.ChronoUnit.DAYS.between(from,to)>365||from.isBefore(java.time.LocalDate.now(clock)))))
            throw new vn.thoxay.exception.ApiException(org.springframework.http.HttpStatus.BAD_REQUEST,"Chọn lịch từ hôm nay, đủ ngày bắt đầu/kết thúc và tối đa 366 ngày");
    }
    private void setStaffing(Job job, JobRequest request) {
        if (!request.isStaffingValid())
            throw new vn.thoxay.exception.ApiException(org.springframework.http.HttpStatus.BAD_REQUEST,"Số lượng từng loại thợ không hợp lệ");
        job.setSkilledWorkers(request.skilledWorkers());
        job.setHelpers(request.helpers());
    }
    private boolean sameWorkTerms(Job job, JobRequest request) {
        return java.util.Objects.equals(job.getTitle().trim(),request.title().trim())
            && java.util.Objects.equals(normalized(job.getDescription()),normalized(request.description()))
            && Double.compare(job.getSalaryPerDay(),request.salaryPerDay())==0
            && java.util.Objects.equals(job.getAddress().trim(),request.address().trim())
            && Double.compare(job.getLatitude(),request.latitude())==0
            && Double.compare(job.getLongitude(),request.longitude())==0
            && java.util.Objects.equals(job.getStartsOn(),request.startsOn())
            && java.util.Objects.equals(job.getEndsOn(),request.endsOn());
    }
    private String normalized(String value) { return value == null ? "" : value.trim(); }
    @Transactional(readOnly = true)
    public List<JobResponse> nearby(double lat, double lng, double radius, String jobType, String sort) {
        if (!current.require(Role.ROLE_WORKER).isAvailable()) return List.of();
        var results = jobs.findNearby(lat, lng, radius).stream()
            .filter(j -> j.getEndsOn()==null||!j.getEndsOn().isBefore(java.time.LocalDate.now(clock)))
            .filter(j -> jobType == null || ("Thợ chính".equals(jobType) ? j.getSkilledWorkers() > 0 : j.getHelpers() > 0))
            .map(j -> JobResponse.of(j, distance(lat, lng, j.getLatitude(), j.getLongitude()), false));
        if ("SALARY_DESC".equals(sort)) results = results.sorted(Comparator.comparingDouble(JobResponse::salaryPerDay)
            .reversed().thenComparingDouble(JobResponse::distanceKm).thenComparing(JobResponse::id));
        return results.toList();
    }
    @Transactional(readOnly = true)
    public List<JobResponse> byContractor(Long id) {
        current.requireOwner(id, Role.ROLE_CONTRACTOR);
        return jobs.findByContractorIdOrderByCreatedAtDesc(id).stream().map(j -> JobResponse.of(j, null)).toList();
    }
    private double distance(double lat, double lng, double targetLat, double targetLng) {
        double a = Math.pow(Math.sin(Math.toRadians(targetLat - lat) / 2), 2)
            + Math.cos(Math.toRadians(lat)) * Math.cos(Math.toRadians(targetLat))
            * Math.pow(Math.sin(Math.toRadians(targetLng - lng) / 2), 2);
        return 6371 * 2 * Math.asin(Math.sqrt(Math.max(0, Math.min(1, a))));
    }
}
