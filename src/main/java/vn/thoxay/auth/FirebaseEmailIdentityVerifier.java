package vn.thoxay.auth;

import com.google.firebase.auth.FirebaseAuth;
import lombok.RequiredArgsConstructor;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import vn.thoxay.exception.ApiException;
import java.util.Locale;
import java.util.Map;

@Component @RequiredArgsConstructor
public class FirebaseEmailIdentityVerifier implements EmailIdentityVerifier {
    private final ObjectProvider<FirebaseAuth> clients;
    private FirebaseAuth client() {
        var client = clients.getIfAvailable();
        if (client == null) throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "Dịch vụ xác minh email chưa sẵn sàng. Vui lòng thử lại sau.");
        return client;
    }
    @Override public Identity verify(String token) {
        var auth = client();
        if (token == null || token.isBlank()) throw invalid();
        try {
            var decoded = auth.verifyIdToken(token, true);
            if (!decoded.isEmailVerified() || decoded.getEmail() == null
                || !(decoded.getClaims().get("firebase") instanceof Map<?,?> firebase)
                || !"password".equals(firebase.get("sign_in_provider"))
                || !(decoded.getClaims().get("auth_time") instanceof Number time)) throw invalid();
            return new Identity(decoded.getUid(), decoded.getEmail().strip().toLowerCase(Locale.ROOT), time.longValue());
        } catch (Exception e) { throw invalid(); }
    }
    @Override public boolean sessionValid(String uid, String email, long authenticatedAt) {
        // Check Firebase revocation too: resetting its password must revoke our API sessions.
        try {
            var user = client().getUser(uid);
            return !user.isDisabled() && user.isEmailVerified() && email.equalsIgnoreCase(user.getEmail())
                && authenticatedAt > 0 && authenticatedAt * 1000 >= user.getTokensValidAfterTimestamp();
        } catch (com.google.firebase.auth.FirebaseAuthException e) {
            if (e.getAuthErrorCode() == com.google.firebase.auth.AuthErrorCode.USER_NOT_FOUND) return false;
            throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "Chưa kiểm tra được phiên đăng nhập. Vui lòng thử lại.");
        }
    }
    private ApiException invalid() { return new ApiException(HttpStatus.UNAUTHORIZED, "Email chưa được xác minh hoặc phiên đăng nhập đã hết hạn. Hãy xác minh email rồi đăng nhập lại."); }
}
