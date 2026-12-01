package vn.thoxay.auth;

import java.util.Map;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.stereotype.Component;
import org.springframework.web.client.*;
import vn.thoxay.exception.ApiException;

/** Resolve the contact alias on the server; never disclose its email to callers. */
@Component
public class FirebasePasswordClient {
    private final String apiKey;
    private final RestTemplate rest;
    public FirebasePasswordClient(@Value("${app.firebase-auth.api-key:}") String apiKey) {
        this.apiKey = apiKey;
        var factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(5000); factory.setReadTimeout(10000);
        this.rest = new RestTemplate(factory);
    }
    public String signIn(String email, String password) {
        if (apiKey.isBlank()) throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "Đăng nhập bằng số điện thoại chưa sẵn sàng. Hãy dùng email hoặc thử lại sau.");
        try {
            var headers = new org.springframework.http.HttpHeaders();
            headers.setContentType(org.springframework.http.MediaType.APPLICATION_JSON);
            headers.setAccept(java.util.List.of(org.springframework.http.MediaType.APPLICATION_JSON));
            var request = new org.springframework.http.HttpEntity<>(Map.of("email", email, "password", password, "returnSecureToken", true), headers);
            var result = rest.postForObject("https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key={key}", request, Map.class, apiKey);
            if (result != null && result.get("idToken") instanceof String token && !token.isBlank()) return token;
            throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "Dịch vụ đăng nhập chưa sẵn sàng. Vui lòng thử lại.");
        } catch (HttpClientErrorException e) {
            if (e.getStatusCode().value() == 429) throw new ApiException(HttpStatus.TOO_MANY_REQUESTS, "Bạn thử quá nhiều lần. Hãy chờ rồi đăng nhập lại.");
            throw new BadCredentialsException("Sai email, số điện thoại hoặc mật khẩu");
        } catch (RestClientException e) {
            throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "Không kết nối được dịch vụ đăng nhập. Vui lòng thử lại.");
        }
    }
}
