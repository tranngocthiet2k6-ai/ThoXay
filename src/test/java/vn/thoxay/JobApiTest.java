package vn.thoxay;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.transaction.annotation.Transactional;
import vn.thoxay.entity.*;
import vn.thoxay.repository.UserRepository;
import vn.thoxay.repository.JobRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import vn.thoxay.security.JwtUtil;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest @AutoConfigureMockMvc @Transactional
class JobApiTest {
    @Autowired MockMvc mvc;
    @Autowired UserRepository users;
    @Autowired JwtUtil jwt;
    @Autowired JobRepository jobs;
    @Autowired ObjectMapper json;
    private final String request = """
        {"title":"Xây nhà phố","description":"Bao cơm trưa","jobType":"Thợ chính",
        "salaryPerDay":500000,"address":"Quận 1","latitude":10.7769,"longitude":106.7009,"requiredWorkers":2,
        "startsOn":"2030-01-01","endsOn":"2030-01-02"}
        """;

    @Test void newJobsRequireAnExplicitSchedule() throws Exception {
        var owner=user("0922222299",Role.ROLE_CONTRACTOR);
        var body=(com.fasterxml.jackson.databind.node.ObjectNode)json.readTree(request);body.remove("startsOn");body.remove("endsOn");
        mvc.perform(post("/api/jobs").header("Authorization",token(owner)).contentType("application/json").content(body.toString()))
            .andExpect(status().isBadRequest());
    }
    @Test void rejectsSalaryAtOrBelow200000WhenPosting() throws Exception {
        User owner = user("0922222226", Role.ROLE_CONTRACTOR);
        for (String amount : new String[]{"0", "199999", "200000"}) {
            mvc.perform(post("/api/jobs").header("Authorization", token(owner)).contentType("application/json")
                .content(request.replace("500000", amount)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("salaryPerDay: Lương phải trên 200.000 VND/ngày"));
        }
    }

    @Test void enforcesSalaryBoundaryOnUpdateAndAcceptsAmountsAboveIt() throws Exception {
        User owner = user("0922222227", Role.ROLE_CONTRACTOR);
        var response = mvc.perform(post("/api/jobs").header("Authorization", token(owner)).contentType("application/json")
            .content(request.replace("500000", "200001")))
            .andExpect(status().isCreated()).andExpect(jsonPath("$.salaryPerDay").value(200001)).andReturn();
        long id = json.readTree(response.getResponse().getContentAsString()).get("id").asLong();
        for (String amount : new String[]{"199999", "200000", "1000000001"}) {
            mvc.perform(put("/api/jobs/" + id).header("Authorization", token(owner)).contentType("application/json")
                .content(request.replace("500000", amount))).andExpect(status().isBadRequest());
        }
        org.assertj.core.api.Assertions.assertThat(jobs.findById(id).orElseThrow().getSalaryPerDay()).isEqualTo(200001);
        mvc.perform(put("/api/jobs/" + id).header("Authorization", token(owner)).contentType("application/json").content(request))
            .andExpect(status().isOk()).andExpect(jsonPath("$.salaryPerDay").value(500000));
    }

    @Test void contractorCreatesAndWorkerFindsJobWithDistance() throws Exception {
        User owner = user("0922222221", Role.ROLE_CONTRACTOR);
        User worker = user("0922222222", Role.ROLE_WORKER);
        mvc.perform(post("/api/jobs").header("Authorization", token(owner)).contentType("application/json").content(request))
            .andExpect(status().isCreated()).andExpect(jsonPath("contractorId").value(owner.getId()))
            .andExpect(jsonPath("status").value("OPEN"));
        mvc.perform(get("/api/jobs/nearby?lat=10.7769&lng=106.7009&radius=10").header("Authorization", token(worker)))
            .andExpect(status().isOk()).andExpect(jsonPath("$[0].title").value("Xây nhà phố"))
            .andExpect(jsonPath("$[0].distanceKm").value(0.0));
        mvc.perform(get("/api/jobs/nearby?lat=21&lng=105&radius=10").header("Authorization", token(worker)))
            .andExpect(status().isOk()).andExpect(jsonPath("$.length()").value(0));
        mvc.perform(get("/api/jobs/contractor/" + owner.getId()).header("Authorization", token(owner)))
            .andExpect(status().isOk()).andExpect(jsonPath("$.length()").value(1));
    }

    @Test void enforcesRoleOwnershipValidationAndDisablesExistingToken() throws Exception {
        User owner = user("0922222223", Role.ROLE_CONTRACTOR);
        User other = user("0922222224", Role.ROLE_CONTRACTOR);
        User worker = user("0922222225", Role.ROLE_WORKER);
        mvc.perform(post("/api/jobs").header("Authorization", token(worker)).contentType("application/json").content(request))
            .andExpect(status().isForbidden());
        mvc.perform(get("/api/jobs/contractor/" + owner.getId()).header("Authorization", token(other)))
            .andExpect(status().isForbidden());
        mvc.perform(post("/api/jobs").header("Authorization", token(owner)).contentType("application/json")
            .content(request.replace("500000", "-1"))).andExpect(status().isBadRequest());
        mvc.perform(get("/api/jobs/nearby?lat=91&lng=106&radius=10").header("Authorization", token(worker)))
            .andExpect(status().isBadRequest());
        String existingToken = token(worker); worker.setActive(false); users.saveAndFlush(worker);
        mvc.perform(get("/api/jobs/nearby?lat=10&lng=106").header("Authorization", existingToken))
            .andExpect(status().isForbidden())
            .andExpect(jsonPath("code").value("ACCOUNT_LOCKED"))
            .andExpect(jsonPath("message").value(vn.thoxay.exception.AccountLockedException.MESSAGE));
    }

    @Test void createsEditsAndFindsMixedStaffingUnderBothTradeFilters() throws Exception {
        User owner = user("0922222230", Role.ROLE_CONTRACTOR);
        User worker = user("0922222231", Role.ROLE_WORKER);
        var body = (com.fasterxml.jackson.databind.node.ObjectNode) json.readTree(request);
        body.put("jobType", "Thợ chính, Phụ hồ").put("requiredWorkers", 5).put("skilledWorkers", 2).put("helpers", 3);
        var result = mvc.perform(post("/api/jobs").header("Authorization", token(owner)).contentType("application/json")
            .content(body.toString())).andExpect(status().isCreated())
            .andExpect(jsonPath("$.skilledWorkers").value(2)).andExpect(jsonPath("$.helpers").value(3))
            .andExpect(jsonPath("$.requiredWorkers").value(5)).andReturn();
        long id = json.readTree(result.getResponse().getContentAsString()).get("id").asLong();
        for (String type : new String[]{"Thợ chính", "Phụ hồ"})
            mvc.perform(get("/api/jobs/nearby").param("lat", "10.7769").param("lng", "106.7009").param("radius", "10")
                .param("jobType", type).header("Authorization", token(worker)))
                .andExpect(status().isOk()).andExpect(jsonPath("$[0].id").value(id))
                .andExpect(jsonPath("$[0].skilledWorkers").value(2)).andExpect(jsonPath("$[0].helpers").value(3));
        body.put("jobType", "Phụ hồ").put("skilledWorkers", 0).put("helpers", 4).put("requiredWorkers", 4);
        mvc.perform(put("/api/jobs/" + id).header("Authorization", token(owner)).contentType("application/json")
            .content(body.toString())).andExpect(status().isOk()).andExpect(jsonPath("$.skilledWorkers").value(0))
            .andExpect(jsonPath("$.helpers").value(4)).andExpect(jsonPath("$.requiredWorkers").value(4));
        mvc.perform(get("/api/jobs/nearby").param("lat", "10.7769").param("lng", "106.7009").param("jobType", "Thợ chính")
            .header("Authorization", token(worker))).andExpect(status().isOk()).andExpect(jsonPath("$.length()").value(0));
        // An older client can still edit a single-trade job; counts follow its total.
        mvc.perform(put("/api/jobs/" + id).header("Authorization", token(owner)).contentType("application/json").content(request))
            .andExpect(status().isOk()).andExpect(jsonPath("$.skilledWorkers").value(2)).andExpect(jsonPath("$.helpers").value(0));
    }

    @Test void rejectsIncompleteNegativeEmptyOverflowOrContradictoryStaffing() throws Exception {
        User owner = user("0922222232", Role.ROLE_CONTRACTOR);
        String[] staffing = {
            "\"skilledWorkers\":1", "\"helpers\":1", "\"skilledWorkers\":-1,\"helpers\":3",
            "\"skilledWorkers\":0,\"helpers\":0", "\"skilledWorkers\":2,\"helpers\":3",
            "\"skilledWorkers\":10000,\"helpers\":1", "\"skilledWorkers\":0,\"helpers\":2"
        };
        for (String fields : staffing) {
            var body = (com.fasterxml.jackson.databind.node.ObjectNode) json.readTree(request);
            body.setAll((com.fasterxml.jackson.databind.node.ObjectNode) json.readTree("{" + fields + "}"));
            mvc.perform(post("/api/jobs").header("Authorization", token(owner)).contentType("application/json")
                .content(body.toString())).andExpect(status().isBadRequest());
        }
        mvc.perform(post("/api/jobs").header("Authorization", token(owner)).contentType("application/json")
            .content(request.replace("Thợ chính", "Thợ chính, Phụ hồ"))).andExpect(status().isBadRequest());
        org.assertj.core.api.Assertions.assertThat(jobs.findByContractorIdOrderByCreatedAtDesc(owner.getId())).isEmpty();
    }

    private String token(User user) { return "Bearer " + jwt.generateToken(user.getPhoneNumber()); }
    private User user(String phone, Role role) {
        User user = new User(); user.setPhoneVerified(true); user.setPhoneNumber(phone); user.setPassword("hash");
        user.setFullName("Tài khoản thử"); user.setRole(role); return users.saveAndFlush(user);
    }
}
