package vn.thoxay;

import org.junit.jupiter.api.*;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.servlet.MockMvc;
import vn.thoxay.entity.*;
import vn.thoxay.repository.*;
import vn.thoxay.security.JwtUtil;
import java.util.List;
import java.util.concurrent.*;
import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest @AutoConfigureMockMvc
class JobLifecycleApiTest {
    @Autowired MockMvc mvc;
    @Autowired UserRepository users;
    @Autowired JobRepository jobs;
    @Autowired JobApplicationRepository applications;
    @Autowired JwtUtil jwt;
    @Autowired vn.thoxay.wallet.WalletAccountRepository wallets;
    @Autowired org.springframework.transaction.PlatformTransactionManager transactions;
    User owner, worker, outsider, admin;

    @BeforeEach void setup() {
        clean();
        owner = user("0955555551", Role.ROLE_CONTRACTOR);
        worker = user("0955555552", Role.ROLE_WORKER);
        outsider = user("0955555553", Role.ROLE_CONTRACTOR);
        admin = user("0955555554", Role.ROLE_ADMIN);
    }
    @AfterEach void clean() { applications.deleteAllInBatch(); jobs.deleteAllInBatch(); users.deleteAllInBatch(); }

    @Test void ownCccdUpdateRequiresHttpsAndInvalidatesVerification() throws Exception {
        worker.setCccdFrontImage("https://example.com/old-front.jpg");
        worker.setCccdBackImage("https://example.com/old-back.jpg");
        worker.setVerified(true); users.saveAndFlush(worker);
        mvc.perform(put("/api/users/me/cccd").header("Authorization", token(worker))
            .contentType("application/json").content("{\"cccdFrontImage\":\"https://example.com/new-front.jpg\",\"cccdBackImage\":\"https://example.com/new-back.jpg\"}"))
            .andExpect(status().isOk()).andExpect(jsonPath("verified").value(false))
            .andExpect(jsonPath("cccdFrontImage").value("https://example.com/new-front.jpg"))
            .andExpect(jsonPath("cccdBackImage").value("https://example.com/new-back.jpg"));
        mvc.perform(get("/api/users/me").header("Authorization", token(worker)))
            .andExpect(status().isOk()).andExpect(jsonPath("password").doesNotExist());
        assertThat(users.findById(owner.getId()).orElseThrow().getCccdFrontImage()).isNull();
        mvc.perform(put("/api/users/me/cccd").header("Authorization", token(worker))
            .contentType("application/json").content("{\"cccdFrontImage\":\"http://example.com/id.jpg\",\"cccdBackImage\":\"https://example.com/back.jpg\"}"))
            .andExpect(status().isBadRequest());
        mvc.perform(post("/admin/users/" + worker.getId() + "/verify").with(csrf())
            .with(org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user(admin.getPhoneNumber()).roles("ADMIN"))
            .param("cccdFrontImage", "https://example.com/old-front.jpg")
            .param("cccdBackImage", "https://example.com/new-back.jpg"))
            .andExpect(flash().attributeExists("error"));
        assertThat(users.findById(worker.getId()).orElseThrow().isVerified()).isFalse();
    }

    @Test void completesAndAveragesActualScoresWithIdempotentRetry() throws Exception {
        Job first = acceptedJob(owner, "Công trình một");
        User waitingWorker = user("0955555555", Role.ROLE_WORKER);
        JobApplication waiting = new JobApplication(); waiting.setJob(first); waiting.setWorker(waitingWorker);
        applications.saveAndFlush(waiting);
        mvc.perform(put("/api/jobs/" + first.getId() + "/complete").header("Authorization", token(owner))
            .contentType("application/json").content(scores(5)))
            .andExpect(status().isOk()).andExpect(jsonPath("status").value("IN_PROGRESS"));
        settle(first,owner);
        assertThat(applications.findById(waiting.getId()).orElseThrow().getStatus()).isEqualTo(ApplicationStatus.REJECTED);
        assertThat(complete(first, 5, owner)).isEqualTo(200);
        Job second = acceptedJob(owner, "Công trình hai");
        assertThat(complete(second, 3, owner)).isEqualTo(200);
        settle(second,owner);
        assertThat(users.findById(worker.getId()).orElseThrow().getRating()).isEqualTo(4.0);
        assertThat(complete(first, 1, owner)).isEqualTo(409);
        mvc.perform(get("/api/applications/worker/" + worker.getId()).header("Authorization", token(worker)))
            .andExpect(status().isOk()).andExpect(jsonPath("$[0].jobRating").value(3));
    }

    @Test void rejectsInvalidRatingsWrongOwnerAndNonParticipantWithoutPartialCompletion() throws Exception {
        Job job = acceptedJob(owner, "Chưa hoàn thành");
        assertThat(complete(job, 5, outsider)).isEqualTo(403);
        assertThat(complete(job, 0, owner)).isEqualTo(400);
        assertThat(complete(job, 6, owner)).isEqualTo(400);
        mvc.perform(put("/api/jobs/" + job.getId() + "/complete").header("Authorization", token(owner))
            .contentType("application/json").content("{\"ratings\":[{\"workerId\":" + outsider.getId() + ",\"stars\":5}]}"))
            .andExpect(status().isBadRequest());
        mvc.perform(put("/api/jobs/" + job.getId() + "/complete").header("Authorization", token(owner))
            .contentType("application/json").content("{\"ratings\":[{\"workerId\":" + worker.getId() + ",\"stars\":5},{\"workerId\":" + worker.getId() + ",\"stars\":4}]}"))
            .andExpect(status().isBadRequest());
        assertThat(jobs.findById(job.getId()).orElseThrow().getStatus()).isEqualTo(JobStatus.IN_PROGRESS);
        assertThat(applications.findByJobIdOrderByAppliedAtDesc(job.getId()).get(0).getWorkerRating()).isNull();
        job.setStatus(JobStatus.OPEN); jobs.saveAndFlush(job);
        assertThat(complete(job, 5, owner)).isEqualTo(409);
    }

    @Test void concurrentDifferentJobsForSameWorkerKeepCorrectAverage() throws Exception {
        worker.setReputationScore(80); users.saveAndFlush(worker);
        Job first = acceptedJob(owner, "Đồng thời A"), second = acceptedJob(outsider, "Đồng thời B");
        ExecutorService pool = Executors.newFixedThreadPool(2);
        CountDownLatch start = new CountDownLatch(1);
        try {
            Future<Integer> a = pool.submit(() -> { start.await();int result=complete(first,5,owner);settle(first,owner);return result; });
            Future<Integer> b = pool.submit(() -> { start.await();int result=complete(second,1,outsider);settle(second,outsider);return result; });
            start.countDown();
            assertThat(List.of(a.get(15, TimeUnit.SECONDS), b.get(15, TimeUnit.SECONDS))).containsOnly(200);
            assertThat(users.findById(worker.getId()).orElseThrow().getRating()).isEqualTo(3.0);
            assertThat(users.findById(worker.getId()).orElseThrow().getReputationScore()).isEqualTo(84);
        } finally { pool.shutdownNow(); }
    }

    @Test void deletingRatedJobRecalculatesAverageFromRemainingJobs() throws Exception {
        Job first = acceptedJob(owner, "Sẽ xóa"), second = acceptedJob(owner, "Còn lại");
        assertThat(complete(first, 5, owner)).isEqualTo(200);
        assertThat(complete(second, 1, owner)).isEqualTo(200);
        settle(first,owner);settle(second,owner);
        mvc.perform(post("/admin/jobs/" + first.getId() + "/delete").with(csrf())
            .with(org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user(admin.getPhoneNumber()).roles("ADMIN")))
            .andExpect(status().is3xxRedirection());
        assertThat(users.findById(worker.getId()).orElseThrow().getRating()).isEqualTo(1.0);
    }

    @Test void filtersTypeAndSortsSalaryWhileHidingContactUntilAcceptance() throws Exception {
        Job low = openJob("Lương thấp", "Phụ hồ", 300000), high = openJob("Lương cao", "Phụ hồ", 700000);
        openJob("Thợ chính", "Thợ chính", 900000);
        mvc.perform(get("/api/jobs/nearby").param("lat", "10").param("lng", "106")
            .param("jobType", "Phụ hồ").param("sort", "SALARY_DESC").header("Authorization", token(worker)))
            .andExpect(status().isOk()).andExpect(jsonPath("$.length()").value(2))
            .andExpect(jsonPath("$[0].id").value(high.getId())).andExpect(jsonPath("$[1].id").value(low.getId()))
            .andExpect(jsonPath("$[0].contractorPhone").doesNotExist());
        mvc.perform(get("/api/jobs/nearby?lat=10&lng=106&sort=INVALID").header("Authorization", token(worker)))
            .andExpect(status().isBadRequest());
    }

    @Test void stoppingRecruitmentSerializesWithApprovalAndNewApplications() throws Exception {
        Job job = openJob("Dừng tuyển đồng thời", "Thợ chính", 500000);
        job.setRequiredWorkers(3); jobs.saveAndFlush(job);
        JobApplication pending = new JobApplication(); pending.setJob(job); pending.setWorker(worker);
        applications.saveAndFlush(pending);
        User newcomer = user("0955555556", Role.ROLE_WORKER);
        ExecutorService pool = Executors.newFixedThreadPool(3);
        CountDownLatch start = new CountDownLatch(1);
        try {
            Future<Integer> stop = pool.submit(() -> {
                start.await();
                return mvc.perform(put("/api/jobs/" + job.getId() + "/stop-recruiting").header("Authorization", token(owner)))
                    .andReturn().getResponse().getStatus();
            });
            Future<Integer> accept = pool.submit(() -> {
                start.await();
                return mvc.perform(put("/api/applications/" + pending.getId() + "/status").header("Authorization", token(owner))
                    .contentType("application/json").content("{\"status\":\"ACCEPTED\"}"))
                    .andReturn().getResponse().getStatus();
            });
            Future<Integer> apply = pool.submit(() -> {
                start.await();
                return mvc.perform(post("/api/applications/apply").header("Authorization", token(newcomer))
                    .contentType("application/json").content("{\"jobId\":" + job.getId() + "}"))
                    .andReturn().getResponse().getStatus();
            });
            start.countDown();
            assertThat(stop.get(15, TimeUnit.SECONDS)).isEqualTo(200);
            int approvalStatus = accept.get(15, TimeUnit.SECONDS);
            assertThat(approvalStatus).isIn(200, 409);
            assertThat(apply.get(15, TimeUnit.SECONDS)).isIn(201, 409);
            assertThat(jobs.findById(job.getId()).orElseThrow().isRecruitmentClosed()).isTrue();
            assertThat(applications.countByJobIdAndStatus(job.getId(), ApplicationStatus.PENDING)).isZero();
            assertThat(applications.findById(pending.getId()).orElseThrow().getStatus())
                .isEqualTo(approvalStatus == 200 ? ApplicationStatus.ACCEPTED : ApplicationStatus.REJECTED);
        } finally { pool.shutdownNow(); }
    }

    private String scores(int stars) { return "{\"ratings\":[{\"workerId\":" + worker.getId() + ",\"stars\":" + stars + "}]}"; }
    private void settle(Job job,User contractor)throws Exception {
        new org.springframework.transaction.support.TransactionTemplate(transactions).executeWithoutResult(tx->{
            var wallet=wallets.findById(contractor.getId()).orElseGet(vn.thoxay.wallet.WalletAccount::new);
            wallet.setUser(users.findById(contractor.getId()).orElseThrow());wallet.setMainBalance(10000000);wallets.saveAndFlush(wallet);
        });
        for(var application:applications.findByJobIdOrderByAppliedAtDesc(job.getId()))
            if(application.getStatus()==ApplicationStatus.ACCEPTED)
                mvc.perform(post("/api/wallet/job-payments").header("Authorization",token(contractor)).contentType("application/json")
                    .content("{\"applicationId\":"+application.getId()+",\"workDays\":1,\"tip\":0,\"bonus\":0}")).andExpect(status().isOk());
    }
    private int complete(Job job, int stars, User contractor) throws Exception {
        return mvc.perform(put("/api/jobs/" + job.getId() + "/complete").header("Authorization", token(contractor))
            .contentType("application/json").content(scores(stars))).andReturn().getResponse().getStatus();
    }
    private Job acceptedJob(User contractor, String title) {
        Job job = openJob(title, "Thợ chính", 500000); job.setContractor(contractor);
        job.setStatus(JobStatus.IN_PROGRESS); jobs.saveAndFlush(job);
        JobApplication application = new JobApplication(); application.setJob(job); application.setWorker(worker);
        application.setStatus(ApplicationStatus.ACCEPTED); applications.saveAndFlush(application); return job;
    }
    private Job openJob(String title, String type, double salary) {
        Job job = new Job(); job.setContractor(owner); job.setTitle(title); job.setJobType(type);
        job.setAddress("TP.HCM"); job.setSalaryPerDay(salary); job.setLatitude(10); job.setLongitude(106);
        job.setRequiredWorkers(1); return jobs.saveAndFlush(job);
    }
    private String token(User user) { return "Bearer " + jwt.generateToken(user.getPhoneNumber()); }
    private User user(String phone, Role role) {
        User user = new User(); user.setPhoneVerified(true); user.setPhoneNumber(phone); user.setPassword("hash");
        user.setFullName("Tài khoản kiểm thử"); user.setRole(role); return users.saveAndFlush(user);
    }
}
