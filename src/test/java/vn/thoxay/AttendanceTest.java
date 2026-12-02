package vn.thoxay;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.*;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.*;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Primary;
import org.springframework.context.annotation.Import;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.transaction.annotation.Transactional;
import vn.thoxay.entity.*;
import vn.thoxay.repository.*;
import vn.thoxay.security.JwtUtil;
import vn.thoxay.attendance.*;
import vn.thoxay.wallet.*;
import java.time.*;
import java.util.*;
import java.awt.image.BufferedImage;
import java.io.*;
import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;
@SpringBootTest @AutoConfigureMockMvc @Transactional @Import(AttendanceTest.TimeConfig.class)
class AttendanceTest {
 @TestConfiguration static class TimeConfig {@Bean @Primary TestClock qaClock(){return new TestClock();}}
 static class TestClock extends Clock {Instant now=Instant.parse("2030-03-01T01:00:00Z");public ZoneId getZone(){return ZoneId.of("Asia/Ho_Chi_Minh");}public Clock withZone(ZoneId zone){return Clock.fixed(now,zone);}public Instant instant(){return now;}}
 @Autowired TestClock clock;@Autowired MockMvc mvc;@Autowired ObjectMapper json;@Autowired UserRepository users;@Autowired JobRepository jobs;@Autowired JobApplicationRepository applications;@Autowired JwtUtil jwt;@Autowired AttendanceRepository records;@Autowired ShiftCodeRepository codes;@Autowired WalletAccountRepository wallets;@Autowired WorkLogRepository logs;
 User worker,owner,outsider;Job job;JobApplication app;
 @Autowired AttendanceCorrectionRepository corrections;
 @Test void forgottenCheckoutCanBeRequestedAndReviewedAfterTheJobEnds()throws Exception{
  mark("check-in",gps(),200);var row=record();var start=row.getCheckedInAt();
  clock.now=Instant.parse("2030-03-04T01:00:00Z");
  correct(worker,row.getVersion(),200,"PENDING");
  var audit=corrections.findByAttendanceIdOrderByIdDesc(row.getId()).get(0);
  assertThat(audit.getOriginalCheckedOutAt()).isNull();
  decision(owner,true,null,"",409);
  decision(owner,true,start.minusSeconds(1),"",409);
  decision(owner,true,Instant.parse("2030-03-02T09:00:00Z"),"",409);
  var end=Instant.parse("2030-03-01T09:00:00Z");decision(owner,true,end,"Đã đối chiếu giờ ra",200);
  assertThat(row.getCheckedOutAt()).isEqualTo(end);assertThat(row.getCheckoutMethod()).isEqualTo("ADJUSTED");
  assertThat(row.getCheckedInAt()).isEqualTo(start);decision(owner,true,end,"",409);
  upload();
 }
 @Test void newWorkLogCannotBeSubmittedWithOnlyOnePhoto()throws Exception{
  mark("check-in",gps(),200);mark("check-out",gps(),200);
  mvc.perform(multipart("/api/applications/"+app.getId()+"/work-logs")
   .file(new MockMultipartFile("photo","qa.png","image/png",png(0x666666)))
   .param("day",LocalDate.now(clock).toString()).header("Authorization",token(worker)))
   .andExpect(status().isBadRequest());
  assertThat(logs.findByAttendanceId(record().getId())).isEmpty();
 }
 @Test void quickUndoPreservesCheckinAndOriginalEvidenceWithoutCreatingAnotherShift()throws Exception{
  mark("check-in",gps(),200);var start=record().getCheckedInAt();clock.now=clock.now.plusSeconds(15);mark("check-out",gps(),200);
  var end=record().getCheckedOutAt();clock.now=clock.now.plusSeconds(120);
  correct(worker,record().getVersion(),200,"AUTO_UNDONE");
  assertThat(record().getCheckedOutAt()).isNull();assertThat(record().getCheckedInAt()).isEqualTo(start);
  var audit=corrections.findByAttendanceIdOrderByIdDesc(record().getId()).get(0);
  assertThat(audit.getOriginalCheckedOutAt()).isEqualTo(end);assertThat(audit.getOriginalLatitude()).isEqualTo(10);
  assertThat(audit.getRequestedBy()).isEqualTo(worker.getId());
  mark("check-in",gps(),200);clock.now=clock.now.plusSeconds(3600);mark("check-out",gps(),200);
  assertThat(records.total(app.getId())).isEqualTo(1);assertThat(record().getCheckedInAt()).isEqualTo(start);
  mvc.perform(get("/api/applications/"+app.getId()+"/attendance").header("Authorization",token(worker)))
   .andExpect(status().isOk()).andExpect(jsonPath("$.items[0].correctionId").value(audit.getId()));
  mvc.perform(get("/api/attendance/"+record().getId()+"/checkout-corrections").header("Authorization",token(owner)))
   .andExpect(status().isOk()).andExpect(jsonPath("$[0].originalCheckedOutAt").value(end.toString()));
  mvc.perform(get("/api/attendance/"+record().getId()+"/checkout-corrections").header("Authorization",token(outsider))).andExpect(status().isNotFound());
 }
 @Test void overdueCorrectionNeedsOwnerAndStaleOrDuplicateRequestsCannotChangeIt()throws Exception{
  mark("check-in",gps(),200);mark("check-out",gps(),200);var version=record().getVersion();clock.now=clock.now.plusSeconds(121);
  correct(outsider,version,404,null);correct(worker,version,200,"PENDING");correct(worker,version,409,null);
  decision(outsider,true,null,"",403);decision(worker,true,null,"",403);
  var end=record().getCheckedOutAt();assertThat(end).isNotNull();
  mvc.perform(uploadRequest()).andExpect(status().isConflict());
  decision(owner,true,null,"Cho tiếp tục ca",200);assertThat(record().getCheckedOutAt()).isNull();
  decision(owner,true,null,"",409);assertThat(corrections.findByAttendanceIdOrderByIdDesc(record().getId())).hasSize(1);
 }
 @Test void approvedDayRequiresOwnerDecisionAndInvalidatesPhotoReviewBeforePayment()throws Exception{
  mark("check-in",gps(),200);mark("check-out",gps(),200);long log=upload();review(log,true,"");
  long oldPhotoVersion=logs.findById(log).orElseThrow().getVersion();correct(worker,record().getVersion(),200,"PENDING");
  assertThat(records.approved(app.getId())).isZero();
  mvc.perform(put("/api/work-logs/"+log+"/review").header("Authorization",token(owner)).contentType("application/json")
   .content(json.writeValueAsString(Map.of("approved",true,"feedback","","version",oldPhotoVersion)))).andExpect(status().isConflict());
  clock.now=clock.now.plusSeconds(600);decision(owner,true,clock.now,"Đối chiếu giờ đúng",200);
  assertThat(record().getCheckoutMethod()).isEqualTo("ADJUSTED");assertThat(logs.findById(log).orElseThrow().getStatus()).isEqualTo("CHANGES_REQUESTED");
  assertThat(logs.findById(log).orElseThrow().getVersion()).isGreaterThan(oldPhotoVersion);assertThat(records.approved(app.getId())).isZero();
  correct(worker,record().getVersion(),200,"PENDING"); // An owner-adjusted checkout never permits self-undo.
  decision(owner,false,null,"Giờ đã đối chiếu",200);
  review(log,true,"");assertThat(records.approved(app.getId())).isEqualTo(1);
 }
 @Test void rejectionKeepsOriginalCheckoutAndRequiresReason()throws Exception{
  mark("check-in",gps(),200);mark("check-out",gps(),200);clock.now=clock.now.plusSeconds(121);
  var original=record().getCheckedOutAt();correct(worker,record().getVersion(),200,"PENDING");
  decision(owner,false,null,"",409);decision(owner,false,null,"Đã xác nhận thợ về đúng giờ",200);
  assertThat(record().getCheckedOutAt()).isEqualTo(original);
  assertThat(corrections.findById(record().getLatestCorrectionId()).orElseThrow().getStatus()).isEqualTo("REJECTED");
 }
 @Test void previousDayCannotReopenButOwnerCanCorrectAnActualEndTime()throws Exception{
  mark("check-in",gps(),200);mark("check-out",gps(),200);var original=record();
  clock.now=clock.now.plusSeconds(86400);
  correctionRequest(original.getId(),worker,original.getVersion(),200);
  correctionDecision(original,owner,true,null,409);
  correctionDecision(original,owner,true,original.getCheckedInAt().minusSeconds(1),409);
  correctionDecision(original,owner,true,clock.now.plusSeconds(10),409);
  correctionDecision(original,owner,true,clock.now,409);
  correctionDecision(original,owner,true,original.getCheckedInAt().plusSeconds(3600),200);
 }
 @Test void settledAttendanceCannotBeChangedEvenDuringQuickUndoWindow()throws Exception{
  mark("check-in",gps(),200);mark("check-out",gps(),200);long log=upload();review(log,true,"");
  app.setWorkerRating(5);applications.saveAndFlush(app);job.setStatus(JobStatus.COMPLETED);jobs.saveAndFlush(job);
  var wallet=new WalletAccount();wallet.setUser(owner);wallet.setMainBalance(1000000);wallets.saveAndFlush(wallet);pay(1,200);
  correct(worker,record().getVersion(),409,null);assertThat(corrections.findByAttendanceIdOrderByIdDesc(record().getId())).isEmpty();
 }
 AttendanceRecord record(){return records.findByApplicationIdAndWorkDay(app.getId(),LocalDate.of(2030,3,1)).orElseThrow();}
 void correct(User actor,long version,int expected,String state)throws Exception{
  var result=correctionRequest(record().getId(),actor,version,expected);if(state!=null)assertThat(json.readTree(result.getResponse().getContentAsString()).get("status").asText()).isEqualTo(state);
 }
 org.springframework.test.web.servlet.MvcResult correctionRequest(long id,User actor,long version,int expected)throws Exception{
  return mvc.perform(post("/api/attendance/"+id+"/checkout-corrections").header("Authorization",token(actor)).contentType("application/json")
   .content(json.writeValueAsString(Map.of("version",version,"reason","Bấm nhầm kết thúc ca")))).andExpect(status().is(expected)).andReturn();
 }
 void decision(User actor,boolean approved,Instant end,String feedback,int expected)throws Exception{
  var row=record();var body=new HashMap<String,Object>();body.put("version",row.getVersion());body.put("approved",approved);body.put("correctedCheckedOutAt",end);body.put("feedback",feedback);
  mvc.perform(put("/api/attendance/"+row.getId()+"/checkout-corrections/"+row.getLatestCorrectionId()).header("Authorization",token(actor)).contentType("application/json").content(json.writeValueAsString(body))).andExpect(status().is(expected));
 }
 void correctionDecision(AttendanceRecord row,User actor,boolean approved,Instant end,int expected)throws Exception{
  decision(actor,approved,end,"Đối chiếu chấm công",expected);
 }
 @BeforeEach void setup(){clock.now=Instant.parse("2030-03-01T01:00:00Z");worker=user("0983333311",Role.ROLE_WORKER);owner=user("0983333312",Role.ROLE_CONTRACTOR);outsider=user("0983333313",Role.ROLE_WORKER);job=new Job();job.setContractor(owner);job.setTitle("Chấm công QA");job.setAddress("QA");job.setJobType("Thợ chính");job.setSalaryPerDay(350000);job.setRequiredWorkers(2);job.setLatitude(10);job.setLongitude(106);job.setStatus(JobStatus.IN_PROGRESS);job.setStartsOn(LocalDate.now(clock));job.setEndsOn(LocalDate.now(clock).plusDays(1));job.setAttendanceRequired(true);jobs.saveAndFlush(job);app=new JobApplication();app.setJob(job);app.setWorker(worker);app.setStatus(ApplicationStatus.ACCEPTED);app.setAgreedDailyRate(350000L);applications.saveAndFlush(app);}
 @Test void newlyPostedJobsRequireAttendanceForSettlement()throws Exception{
  mvc.perform(post("/api/jobs").header("Authorization",token(owner)).contentType("application/json").content(json.writeValueAsString(Map.of("title","Việc mới","jobType","Thợ chính","salaryPerDay",350000,"address","QA","latitude",10,"longitude",106,"requiredWorkers",1,"startsOn",LocalDate.now(clock),"endsOn",LocalDate.now(clock)))))
   .andExpect(status().isCreated()).andExpect(jsonPath("$.attendanceRequired").value(true));
 }
 @Test void gpsChecksDistanceAccuracyOwnershipAndIdempotence()throws Exception{
  mark("check-out",gps(),409);mark("check-in",Map.of("latitude",11,"longitude",106,"accuracyMeters",10),409);mark("check-in",Map.of("latitude",10,"longitude",106,"accuracyMeters",201),409);
  mark("check-in",gps(),200);mark("check-in",gps(),200);assertThat(records.total(app.getId())).isEqualTo(1);
  clock.now=clock.now.plusSeconds(3600);mark("check-out",gps(),200);mark("check-out",gps(),200);
  var row=records.findByApplicationIdAndWorkDay(app.getId(),LocalDate.now(clock)).orElseThrow();assertThat(row.getCheckinMethod()).isEqualTo("GPS");assertThat(row.getCheckedOutAt()).isAfter(row.getCheckedInAt());
  mvc.perform(get("/api/applications/"+app.getId()+"/attendance").header("Authorization",token(outsider))).andExpect(status().isNotFound());
  mvc.perform(post("/api/applications/"+app.getId()+"/attendance/check-in").header("Authorization",token(outsider)).contentType("application/json").content(json.writeValueAsString(gps()))).andExpect(status().isNotFound());
 }
 @Test void largeSitesAllowFiveHundredMetersWithoutAcceptingUnboundedGpsError()throws Exception{
  mark("check-in",Map.of("latitude",10.0054,"longitude",106,"accuracyMeters",150),409);
  mark("check-in",Map.of("latitude",10.0036,"longitude",106,"accuracyMeters",201),409);
  mark("check-in",Map.of("latitude",10.0036,"longitude",106,"accuracyMeters",150),200);
  assertThat(record().getCheckinAccuracy()).isEqualTo(150);
 }
 @Test void typedShiftCodesCannotBeUsedForTheOppositeAction()throws Exception{
  String out=typedCode(true);assertThat(out).startsWith("OUT_");
  mark("check-in",Map.of("qrToken",out),409);assertThat(records.total(app.getId())).isZero();
  String in=typedCode(false);assertThat(in).startsWith("IN_");
  mark("check-in",Map.of("qrToken",in),200);
  mark("check-out",Map.of("qrToken",in),409);assertThat(record().getCheckedOutAt()).isNull();
  out=typedCode(true);mark("check-out",Map.of("qrToken",out),200);
  assertThat(record().getCheckoutMethod()).isEqualTo("QR");
 }
 String typedCode(boolean checkout)throws Exception{
  var result=mvc.perform(post("/api/jobs/"+job.getId()+"/attendance/shift-code").param("checkout",Boolean.toString(checkout)).header("Authorization",token(owner)))
    .andExpect(status().isOk()).andReturn();
  return json.readTree(result.getResponse().getContentAsString()).path("token").asText();
 }
 @Test void shiftCodesAreHashedRotatableAndExpireAfterFiveMinutes()throws Exception{
  String first=code();assertThat(first).hasSize(43);assertThat(codes.findById(job.getId()).orElseThrow().getTokenHash()).hasSize(64).isNotEqualTo(first);
  mark("check-in",Map.of("qrToken",first),200);String second=code();assertThat(second).isNotEqualTo(first);mark("check-out",Map.of("qrToken",first),409);
  clock.now=clock.now.plusSeconds(301);mark("check-out",Map.of("qrToken",second),409);String third=code();mark("check-out",Map.of("qrToken",third),200);
  mvc.perform(post("/api/jobs/"+job.getId()+"/attendance/shift-code").header("Authorization",token(outsider))).andExpect(status().isForbidden());
 }
 @Test void datesUseVietnamDayAndRejectOutsideSchedule()throws Exception{
  clock.now=Instant.parse("2030-02-28T18:00:00Z");mark("check-in",gps(),200);
  assertThat(records.findByApplicationIdAndWorkDay(app.getId(),LocalDate.of(2030,3,1))).isPresent();
  clock.now=Instant.parse("2030-03-03T01:00:00Z");mark("check-in",gps(),409);
 }
 @Test void workPhotoRequiresCheckoutAndIsPrivateToJobParticipants()throws Exception{
  mark("check-in",gps(),200);
  mvc.perform(uploadRequest()).andExpect(status().isConflict());mark("check-out",gps(),200);long log=upload();
  mvc.perform(get("/api/work-logs/"+log+"/photo").header("Authorization",token(outsider))).andExpect(status().isNotFound());
  mvc.perform(get("/api/work-logs/"+log+"/photo").header("Authorization",token(owner))).andExpect(status().isOk()).andExpect(header().string("Cache-Control","no-store"));
  mvc.perform(put("/api/work-logs/"+log+"/review").header("Authorization",token(worker)).contentType("application/json").content("{\"approved\":true,\"feedback\":\"\",\"version\":0}")).andExpect(status().isForbidden());
  review(log,false,"Chụp rõ phần tô tường");long revised=upload();assertThat(revised).isEqualTo(log);review(log,true,"");mvc.perform(uploadRequest()).andExpect(status().isConflict());
 }
 @Test void changedPhotoRequiresReviewerToReloadVersion()throws Exception{
  mark("check-in",gps(),200);mark("check-out",gps(),200);long log=upload();long version=logs.findById(log).orElseThrow().getVersion();
  mvc.perform(uploadRequest("Ảnh cập nhật mới")).andExpect(status().isOk());
  mvc.perform(put("/api/work-logs/"+log+"/review").header("Authorization",token(owner)).contentType("application/json").content(json.writeValueAsString(Map.of("approved",true,"feedback","","version",version)))).andExpect(status().isConflict());
  assertThat(logs.findById(log).orElseThrow().getStatus()).isEqualTo("PENDING");review(log,true,"");
 }
 @Test void adminCanInspectAttendanceWithPrivateImageSession()throws Exception{
  mark("check-in",gps(),200);mark("check-out",gps(),200);long log=upload();var admin=user("0983333314",Role.ROLE_ADMIN);
  mvc.perform(get("/admin/jobs/"+job.getId()+"/attendance").param("day",LocalDate.now(clock).toString()).with(org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user(admin.getPhoneNumber()).roles("ADMIN"))).andExpect(status().isOk()).andExpect(content().string(org.hamcrest.Matchers.containsString("08:00")));
  mvc.perform(get("/admin/work-logs/"+log+"/photo").with(org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user(admin.getPhoneNumber()).roles("ADMIN"))).andExpect(status().isOk());
 }
 @Test void paymentWaitsForReviewedDaysAndCannotDoublePay()throws Exception{
  app.setWorkerRating(5);applications.saveAndFlush(app);job.setStatus(JobStatus.COMPLETED);jobs.saveAndFlush(job);pay(1,409);
  job.setStatus(JobStatus.IN_PROGRESS);jobs.saveAndFlush(job);mark("check-in",gps(),200);mark("check-out",gps(),200);long log=upload();job.setStatus(JobStatus.COMPLETED);jobs.saveAndFlush(job);pay(1,409);review(log,true,"");
  var wallet=new WalletAccount();wallet.setUser(owner);wallet.setMainBalance(1000000);wallets.saveAndFlush(wallet);pay(2,409);pay(1,200);pay(1,200);
  assertThat(wallets.findById(worker.getId()).orElseThrow().getMainBalance()).isEqualTo(350000);
  mvc.perform(uploadRequest()).andExpect(status().isConflict());
 }
 @Test void twoPhotosAreNormalizedAndBothKeepParticipantOnlyAccess()throws Exception{
  mark("check-in",gps(),200);mark("check-out",gps(),200);
  var result=mvc.perform(twoPhotosRequest(png(0x336699))).andExpect(status().isOk()).andExpect(jsonPath("$.items[0].hasDetailPhoto").value(true)).andReturn();
  long id=json.readTree(result.getResponse().getContentAsString()).get("items").get(0).get("logId").asLong();
  var stored=logs.findById(id).orElseThrow();assertThat(stored.getDetailPhoto()).isNotEmpty();
  mvc.perform(get("/api/work-logs/"+id+"/photo").param("detail","true").header("Authorization",token(owner))).andExpect(status().isOk()).andExpect(content().bytes(stored.getDetailPhoto())).andExpect(header().string("Cache-Control","no-store"));
  mvc.perform(get("/api/work-logs/"+id+"/photo").param("detail","true").header("Authorization",token(outsider))).andExpect(status().isNotFound());
  var admin=user("0983333314",Role.ROLE_ADMIN);
  mvc.perform(get("/admin/work-logs/"+id+"/photo").param("detail","true").with(org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user(admin.getPhoneNumber()).roles("ADMIN"))).andExpect(status().isOk()).andExpect(content().bytes(stored.getDetailPhoto()));
 }
 @Test void invalidDetailDoesNotReplaceEitherPreviouslyStoredPhoto()throws Exception{
  mark("check-in",gps(),200);mark("check-out",gps(),200);
  mvc.perform(twoPhotosRequest(png(0x336699))).andExpect(status().isOk());
  var record=records.findByApplicationIdAndWorkDay(app.getId(),LocalDate.now(clock)).orElseThrow();
  var stored=logs.findByAttendanceId(record.getId()).orElseThrow();var photo=stored.getPhoto().clone();var detail=stored.getDetailPhoto().clone();var version=stored.getVersion();
  mvc.perform(twoPhotosRequest("invalid photo".getBytes(java.nio.charset.StandardCharsets.UTF_8))).andExpect(status().isBadRequest());
  assertThat(stored.getPhoto()).isEqualTo(photo);assertThat(stored.getDetailPhoto()).isEqualTo(detail);assertThat(stored.getVersion()).isEqualTo(version);
 }
 @Test void replacingOnlyDetailInvalidatesOldReviewAndLegacyLogsStillWork()throws Exception{
  mark("check-in",gps(),200);mark("check-out",gps(),200);var legacy=new WorkLog();legacy.setAttendance(record());legacy.setPhoto(png(0x666666));legacy.setRequiresDetailPhoto(false);long id=logs.saveAndFlush(legacy).getId();
  mvc.perform(get("/api/work-logs/"+id+"/photo").param("detail","true").header("Authorization",token(owner))).andExpect(status().isNotFound());
  mvc.perform(twoPhotosRequest(png(0x336699))).andExpect(status().isOk());long oldVersion=logs.findById(id).orElseThrow().getVersion();
  mvc.perform(twoPhotosRequest(png(0x993366))).andExpect(status().isOk());
  mvc.perform(put("/api/work-logs/"+id+"/review").header("Authorization",token(owner)).contentType("application/json").content(json.writeValueAsString(Map.of("approved",true,"feedback","","version",oldVersion)))).andExpect(status().isConflict());
  review(id,true,"");mvc.perform(twoPhotosRequest(png(0x336699))).andExpect(status().isConflict());
 }
 byte[] png(int color)throws Exception{var image=new BufferedImage(320,240,BufferedImage.TYPE_INT_RGB);for(int x=0;x<320;x++)for(int y=0;y<240;y++)image.setRGB(x,y,color);var out=new ByteArrayOutputStream();javax.imageio.ImageIO.write(image,"png",out);return out.toByteArray();}
 org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder twoPhotosRequest(byte[] detail)throws Exception{return multipart("/api/applications/"+app.getId()+"/work-logs").file(new MockMultipartFile("photo","overview.png","image/png",png(0x666666))).file(new MockMultipartFile("detailPhoto","detail.png","image/png",detail)).param("day",LocalDate.now(clock).toString()).param("caption","Toàn cảnh và chi tiết").header("Authorization",token(worker));}
 void pay(int days,int status)throws Exception{mvc.perform(post("/api/wallet/job-payments").header("Authorization",token(owner)).contentType("application/json").content(json.writeValueAsString(Map.of("applicationId",app.getId(),"workDays",days,"tip",0,"bonus",0)))).andExpect(status().is(status));}
 void mark(String action,Map<String,Object> body,int status)throws Exception{mvc.perform(post("/api/applications/"+app.getId()+"/attendance/"+action).header("Authorization",token(worker)).contentType("application/json").content(json.writeValueAsString(body))).andExpect(status().is(status));}
 String code()throws Exception{var r=mvc.perform(post("/api/jobs/"+job.getId()+"/attendance/shift-code").header("Authorization",token(owner))).andExpect(status().isOk()).andReturn();return json.readTree(r.getResponse().getContentAsString()).get("token").asText();}
 long upload()throws Exception{var r=mvc.perform(uploadRequest()).andExpect(status().isOk()).andReturn();return json.readTree(r.getResponse().getContentAsString()).get("items").get(0).get("logId").asLong();}
 org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder uploadRequest()throws Exception{return uploadRequest("Tiến độ trong ngày QA");}
 org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder uploadRequest(String caption)throws Exception{var out=new ByteArrayOutputStream();javax.imageio.ImageIO.write(new BufferedImage(320,240,BufferedImage.TYPE_INT_RGB),"png",out);return multipart("/api/applications/"+app.getId()+"/work-logs").file(new MockMultipartFile("photo","qa.png","image/png",out.toByteArray())).file(new MockMultipartFile("detailPhoto","detail.png","image/png",png(0x336699))).param("day",record().getWorkDay().toString()).param("caption",caption).header("Authorization",token(worker));}
 void review(long id,boolean approved,String feedback)throws Exception{mvc.perform(put("/api/work-logs/"+id+"/review").header("Authorization",token(owner)).contentType("application/json").content(json.writeValueAsString(Map.of("approved",approved,"feedback",feedback,"version",logs.findById(id).orElseThrow().getVersion())))).andExpect(status().isOk());}
 Map<String,Object> gps(){return Map.of("latitude",10,"longitude",106,"accuracyMeters",10);}
 User user(String phone,Role role){var u = new User(); u.setPhoneVerified(true);u.setPhoneNumber(phone);u.setFullName("QA");u.setPassword("hash");u.setRole(role);return users.saveAndFlush(u);}
 String token(User u){return "Bearer "+jwt.generateToken(u.getPhoneNumber());}
}
