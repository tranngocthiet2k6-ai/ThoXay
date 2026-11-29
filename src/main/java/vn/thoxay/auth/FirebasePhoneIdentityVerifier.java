package vn.thoxay.auth;
import com.google.firebase.auth.FirebaseAuth;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import lombok.RequiredArgsConstructor;
import vn.thoxay.exception.ApiException;
import java.time.Instant;
import java.util.Map;

@Component @RequiredArgsConstructor
public class FirebasePhoneIdentityVerifier implements PhoneIdentityVerifier {
    private final ObjectProvider<FirebaseAuth> clients;
    @Override public void requireConfigured(){
        if(clients.getIfAvailable()==null)throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE,"Firebase xác minh điện thoại chưa được cấu hình. Vui lòng liên hệ quản trị viên.");
    }
    @Override public Identity verify(String token,String phone){
        requireConfigured();
        try{
            var decoded=clients.getObject().verifyIdToken(token,true);
            var firebase=decoded.getClaims().get("firebase");
            var time=decoded.getClaims().get("auth_time");
            if(!(firebase instanceof Map<?,?> claims)||!"phone".equals(claims.get("sign_in_provider"))
                ||!phone.equals(decoded.getClaims().get("phone_number"))||!(time instanceof Number at))throw invalid();
            return new Identity(decoded.getUid(),Instant.ofEpochSecond(at.longValue()));
        }catch(Exception e){throw invalid();}
    }
    private ApiException invalid(){return new ApiException(HttpStatus.BAD_REQUEST,"Xác minh Firebase không hợp lệ hoặc đã hết hạn. Hãy nhận mã OTP mới.");}
}
