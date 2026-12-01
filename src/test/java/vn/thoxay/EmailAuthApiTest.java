package vn.thoxay;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.transaction.annotation.Transactional;
import com.fasterxml.jackson.databind.ObjectMapper;
import vn.thoxay.repository.UserRepository;
import vn.thoxay.security.JwtUtil;
import java.util.Map;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;
import static org.assertj.core.api.Assertions.*;

@SpringBootTest @AutoConfigureMockMvc @Transactional @Import(PhoneVerificationFixtures.class)
class EmailAuthApiTest {
    @Autowired MockMvc mvc; @Autowired ObjectMapper json; @Autowired UserRepository users; @Autowired JwtUtil jwt;
    Map<String,Object> registration(String phone,String email){return Map.of("phoneNumber",phone,"password","Password123","fullName","Email QA","role","ROLE_WORKER","firebaseIdToken","qa-email:"+email);}
    String register(String phone,String email)throws Exception{
        var result=mvc.perform(post("/api/auth/register").with(r->{r.setRemoteAddr(phone);return r;}).contentType("application/json").content(json.writeValueAsString(registration(phone,email))))
            .andExpect(status().isCreated()).andExpect(jsonPath("emailVerified").value(true)).andExpect(jsonPath("phoneVerified").value(false)).andReturn();
        return json.readTree(result.getResponse().getContentAsString()).get("token").asText();
    }
    @Test void sameVerifiedAccountAcceptsEmailAndPhoneWithTheFirebasePassword()throws Exception{
        String token=register("0908888101","worker1@example.invalid");
        mvc.perform(get("/api/users/me").header("Authorization","Bearer "+token)).andExpect(status().isOk());
        mvc.perform(post("/api/auth/login").contentType("application/json").content("{\"phoneNumber\":\"0908888101\",\"password\":\"Password123\"}")).andExpect(status().isOk()).andExpect(jsonPath("email").value("worker1@example.invalid"));
        mvc.perform(post("/api/auth/login").contentType("application/json").content("{\"phoneNumber\":\"0908888101\",\"password\":\"WrongPassword123\"}")).andExpect(status().isUnauthorized());
        mvc.perform(post("/api/auth/email-login").contentType("application/json").content("{\"firebaseIdToken\":\"qa-email:worker1@example.invalid\"}")).andExpect(status().isOk());
        var user=users.findByPhoneNumber("0908888101").orElseThrow();
        var withoutFirebaseTime=jwt.generateToken(user.getPhoneNumber(),user.getSecurityVersion(),user.getId());
        mvc.perform(get("/api/users/me").header("Authorization","Bearer "+withoutFirebaseTime)).andExpect(status().isUnauthorized());
        user.setActive(false);users.saveAndFlush(user);
        mvc.perform(get("/api/users/me").header("Authorization","Bearer "+token)).andExpect(status().isForbidden()).andExpect(jsonPath("code").value("ACCOUNT_LOCKED"));
    }
    @Test void emailCannotBeReusedForAnotherPhoneOrEscalateToAdmin()throws Exception{
        register("0908888102","worker2@example.invalid");
        mvc.perform(post("/api/auth/register").with(r->{r.setRemoteAddr("email-duplicate");return r;}).contentType("application/json").content(json.writeValueAsString(registration("0908888103","WORKER2@example.invalid")))).andExpect(status().isConflict());
        assertThat(users.findByPhoneNumber("0908888103")).isEmpty();
        var body=new java.util.HashMap<>(registration("0908888104","worker4@example.invalid"));body.put("role","ROLE_ADMIN");
        mvc.perform(post("/api/auth/register").contentType("application/json").content(json.writeValueAsString(body))).andExpect(status().isBadRequest());
    }
    @Test void contactChangeRequiresTheSameVerifiedEmailAndNeverRequiresSms()throws Exception{
        String token=register("0908888105","worker5@example.invalid");
        var change=new java.util.HashMap<>(Map.of("phoneNumber","0908888106","currentPassword","Password123","firebaseIdToken","qa-email:another@example.invalid"));
        mvc.perform(put("/api/users/me/settings/phone").header("Authorization","Bearer "+token).contentType("application/json").content(json.writeValueAsString(change))).andExpect(status().isUnauthorized());
        change.put("firebaseIdToken","qa-email:worker5@example.invalid");
        mvc.perform(put("/api/users/me/settings/phone").header("Authorization","Bearer "+token).contentType("application/json").content(json.writeValueAsString(change))).andExpect(status().isOk()).andExpect(jsonPath("phoneVerified").value(false));
        mvc.perform(get("/api/users/me").header("Authorization","Bearer "+token)).andExpect(status().isUnauthorized());
    }
    @Test void forgedEmailProofCannotCreateAnAccount()throws Exception{
        var body=new java.util.HashMap<>(registration("0908888107","worker7@example.invalid"));body.put("firebaseIdToken","forged");
        mvc.perform(post("/api/auth/register").with(r->{r.setRemoteAddr("email-forged");return r;}).contentType("application/json").content(json.writeValueAsString(body))).andExpect(status().isUnauthorized());
        assertThat(users.findByPhoneNumber("0908888107")).isEmpty();
    }
}
