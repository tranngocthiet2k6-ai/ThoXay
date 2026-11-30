package vn.thoxay;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.*;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.context.annotation.Import;
import org.springframework.test.web.servlet.MockMvc;
import vn.thoxay.auth.*;
import vn.thoxay.repository.*;
import vn.thoxay.entity.*;
import vn.thoxay.security.JwtUtil;
import java.util.*;
import static org.assertj.core.api.Assertions.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest @AutoConfigureMockMvc @Import(PhoneVerificationFixtures.class)
class PhoneVerificationApiTest {
    @Autowired MockMvc mvc;@Autowired ObjectMapper json;@Autowired PhoneVerificationService phones;
    @Autowired UserRepository users;@Autowired PhoneVerificationRepository proofs;@Autowired JwtUtil jwt;
    @Autowired JobRepository jobs;@Autowired org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder encoder;
    @Autowired FirebasePhoneIdentityVerifier realGateway;
    @AfterEach void clean(){jobs.deleteAllInBatch();users.deleteAllInBatch();proofs.deleteAllInBatch();}
    @Test void passwordRecoveryRevokesOldJwtAndCannotReuseTheProof()throws Exception{
        var user=new User();user.setPhoneNumber("0901234507");user.setPassword(encoder.encode("Oldpass123"));user.setFullName("QA");user.setRole(Role.ROLE_WORKER);users.saveAndFlush(user);
        var old=jwt.generateToken(user.getPhoneNumber(),user.getSecurityVersion(),user.getId());
        var id=PhoneVerificationFixtures.proof(phones,user.getPhoneNumber(),"RESET_PASSWORD",null);
        var body=json.writeValueAsString(Map.of("phoneNumber",user.getPhoneNumber(),"verificationId",id,"newPassword","Newpass456"));
        mvc.perform(post("/api/auth/reset-password").contentType("application/json").content(body)).andExpect(status().isOk());
        mvc.perform(post("/api/auth/reset-password").contentType("application/json").content(body)).andExpect(status().isBadRequest());
        mvc.perform(get("/api/users/me").header("Authorization","Bearer "+old)).andExpect(status().isUnauthorized());
        mvc.perform(post("/api/auth/login").contentType("application/json").content(json.writeValueAsString(Map.of("phoneNumber",user.getPhoneNumber(),"password","Newpass456"))))
            .andExpect(status().isOk()).andExpect(jsonPath("$.phoneVerified").value(true));
        assertThat(encoder.matches("Newpass456",users.findById(user.getId()).orElseThrow().getPassword())).isTrue();
    }
    @Test void existingUnverifiedAccountMustVerifyBeforePosting()throws Exception{
        var user=new User();user.setPhoneNumber("0901234508");user.setPassword("hash");user.setFullName("QA");user.setRole(Role.ROLE_CONTRACTOR);users.saveAndFlush(user);
        String token="Bearer "+jwt.generateToken(user.getPhoneNumber(),0,user.getId());
        var body="{\"title\":\"QA\",\"jobType\":\"Thợ chính\",\"salaryPerDay\":350000,\"address\":\"QA\",\"latitude\":10,\"longitude\":106,\"requiredWorkers\":1,\"startsOn\":\"2030-01-01\",\"endsOn\":\"2030-01-02\"}";
        mvc.perform(post("/api/jobs").header("Authorization",token).contentType("application/json").content(body)).andExpect(status().isForbidden());
        var id=PhoneVerificationFixtures.proof(phones,user.getPhoneNumber(),"VERIFY_PHONE",user.getId());
        mvc.perform(post("/api/users/me/verify-phone").header("Authorization",token).contentType("application/json").content(json.writeValueAsString(Map.of("verificationId",id))))
            .andExpect(status().isOk()).andExpect(jsonPath("$.phoneVerified").value(true));
        mvc.perform(post("/api/jobs").header("Authorization",token).contentType("application/json").content(body)).andExpect(status().isCreated());
    }
    @Test void loginAttemptsAreThrottledBeforeUnlimitedPasswordGuessing()throws Exception{
        for(int i=0;i<10;i++)mvc.perform(post("/api/auth/login").contentType("application/json").content("{\"phoneNumber\":\"0901234509\",\"password\":\"Wrongpass123\"}")).andExpect(status().isUnauthorized());
        mvc.perform(post("/api/auth/login").contentType("application/json").content("{\"phoneNumber\":\"0901234509\",\"password\":\"Wrongpass123\"}")).andExpect(status().isTooManyRequests());
    }
    @Test void missingRealProviderConfigurationNeverSendsOrApprovesAnOtp(){
        assertThatThrownBy(()->realGateway.requireConfigured()).isInstanceOf(vn.thoxay.exception.ApiException.class)
            .satisfies(error->assertThat(((vn.thoxay.exception.ApiException)error).getStatus().value()).isEqualTo(503));
    }
    @Test void signupRequiresVerifiedEmailAndDoesNotClaimTheContactPhoneIsVerified()throws Exception{
        var body=new HashMap<String,Object>(Map.of("phoneNumber","0901234501","password","Password123","fullName","OTP QA","role","ROLE_WORKER"));
        mvc.perform(post("/api/auth/register").contentType("application/json").content(json.writeValueAsString(body))).andExpect(status().isBadRequest());
        assertThat(users.findByPhoneNumber("0901234501")).isEmpty();
        body.put("firebaseIdToken","qa-email:phone-test@example.invalid");
        mvc.perform(post("/api/auth/register").contentType("application/json").content(json.writeValueAsString(body))).andExpect(status().isCreated()).andExpect(jsonPath("$.phoneVerified").value(false)).andExpect(jsonPath("$.emailVerified").value(true));
        body.put("phoneNumber","0901234502");mvc.perform(post("/api/auth/register").contentType("application/json").content(json.writeValueAsString(body))).andExpect(status().isConflict());
        assertThat(users.findByPhoneNumber("0901234502")).isEmpty();
    }
    @Test void wrongCodeAttemptsPersistAndExhaustedChallengeCannotBeUsed()throws Exception{
        var id=phones.start("0901234503","REGISTER",null,"qa-attempts").verificationId();
        for(int i=0;i<5;i++)mvc.perform(post("/api/auth/phone-verifications/check").contentType("application/json").content(json.writeValueAsString(Map.of("verificationId",id,"firebaseIdToken","000000")))).andExpect(status().isBadRequest());
        assertThat(proofs.findById(id).orElseThrow().getAttempts()).isEqualTo(5);
        mvc.perform(post("/api/auth/phone-verifications/check").contentType("application/json").content(json.writeValueAsString(Map.of("verificationId",id,"firebaseIdToken","123456")))).andExpect(status().isTooManyRequests());
    }
    @Test void expiredProofAndWrongPurposeCannotCreateAccount()throws Exception{
        var id=PhoneVerificationFixtures.proof(phones,"0901234504","RESET_PASSWORD",null);
        var body=new HashMap<String,Object>(Map.of("phoneNumber","0901234504","password","Password123","fullName","OTP QA","role","ROLE_WORKER","verificationId",id));
        mvc.perform(post("/api/auth/register").contentType("application/json").content(json.writeValueAsString(body))).andExpect(status().isBadRequest());
        var row=proofs.findById(id).orElseThrow();row.setPurpose("REGISTER");row.setExpiresAt(java.time.Instant.EPOCH);proofs.saveAndFlush(row);
        mvc.perform(post("/api/auth/register").contentType("application/json").content(json.writeValueAsString(body))).andExpect(status().isBadRequest());
    }
    @Test void resendIsLimitedAndPrivateVerificationCannotBeCheckedAnonymously()throws Exception{
        phones.start("0901234505","REGISTER",null,"qa-rate");
        mvc.perform(post("/api/auth/phone-verifications").contentType("application/json").content("{\"phoneNumber\":\"0901234505\",\"purpose\":\"REGISTER\"}")).andExpect(status().isTooManyRequests());
        var user=new User();user.setPhoneNumber("0901234506");user.setPassword("hash");user.setFullName("QA");user.setRole(Role.ROLE_WORKER);users.saveAndFlush(user);
        var id=phones.start(user.getPhoneNumber(),"VERIFY_PHONE",user.getId(),"qa-private").verificationId();
        mvc.perform(post("/api/auth/phone-verifications/check").contentType("application/json").content(json.writeValueAsString(Map.of("verificationId",id,"firebaseIdToken","123456")))).andExpect(status().isBadRequest());
    }
}
