package vn.thoxay;

import org.junit.jupiter.api.Test;
import org.springframework.http.*;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.web.client.RestTemplate;
import org.springframework.security.authentication.BadCredentialsException;
import vn.thoxay.auth.FirebasePasswordClient;
import static org.assertj.core.api.Assertions.*;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.*;
import static org.springframework.test.web.client.response.MockRestResponseCreators.*;

class FirebasePasswordClientTest {
    @Test void usesFirebasePasswordAndNeverReturnsTheEmailOrRefreshToken() {
        var client = new FirebasePasswordClient("public-test-key");
        var server = MockRestServiceServer.createServer((RestTemplate)ReflectionTestUtils.getField(client,"rest"));
        server.expect(requestTo("https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=public-test-key"))
            .andExpect(method(HttpMethod.POST))
            .andExpect(content().json("{\"email\":\"worker@example.invalid\",\"password\":\"fixture-password\",\"returnSecureToken\":true}"))
            .andRespond(withSuccess("{\"idToken\":\"verified-by-next-step\",\"refreshToken\":\"unused\"}",MediaType.APPLICATION_JSON));
        assertThat(client.signIn("worker@example.invalid","fixture-password")).isEqualTo("verified-by-next-step");
        server.verify();
    }
    @Test void wrongPasswordHasGenericErrorAndProviderOutageFailsClosed() {
        var client = new FirebasePasswordClient("public-test-key");
        var server = MockRestServiceServer.createServer((RestTemplate)ReflectionTestUtils.getField(client,"rest"));
        server.expect(anything()).andRespond(withBadRequest().body("{\"error\":\"EMAIL_NOT_FOUND private@example.invalid\"}"));
        server.expect(anything()).andRespond(withServerError());
        assertThatThrownBy(()->client.signIn("private@example.invalid","wrong-password"))
            .isInstanceOf(BadCredentialsException.class).hasMessageNotContaining("private@example.invalid");
        assertThatThrownBy(()->client.signIn("private@example.invalid","wrong-password"))
            .isInstanceOf(vn.thoxay.exception.ApiException.class).hasMessageNotContaining("private@example.invalid");
        server.verify();
    }
}
