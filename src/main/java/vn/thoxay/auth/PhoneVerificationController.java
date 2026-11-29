package vn.thoxay.auth;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.*;
import jakarta.servlet.http.HttpServletRequest;
import vn.thoxay.security.CurrentUser;
import java.util.UUID;

@RestController @RequiredArgsConstructor
public class PhoneVerificationController {
    private final PhoneVerificationService phones;
    private final CurrentUser current;
    private final vn.thoxay.service.AuthService auth;
    public record Proof(@NotNull UUID verificationId) { }
    @PostMapping("/api/users/me/verify-phone")
    public vn.thoxay.dto.AuthResponse confirm(@Valid @RequestBody Proof body){return auth.verifyCurrentPhone(body.verificationId());}
    public record Start(@NotBlank String phoneNumber,@NotBlank @Pattern(regexp="REGISTER|RESET_PASSWORD") String purpose) { }
    public record AccountStart(@NotBlank String phoneNumber,@NotBlank @Pattern(regexp="VERIFY_PHONE|CHANGE_PHONE") String purpose) { }
    public record Check(@NotNull UUID verificationId,@NotBlank @Size(max=16000) String firebaseIdToken) {
        @Override public String toString(){return "PhoneVerificationCheck[redacted]";}
    }
    @PostMapping("/api/auth/phone-verifications")
    public PhoneVerificationService.Challenge start(@Valid @RequestBody Start body,HttpServletRequest request){return phones.start(body.phoneNumber(),body.purpose(),null,request.getRemoteAddr());}
    @PostMapping("/api/auth/phone-verifications/check")
    public PhoneVerificationService.Challenge verify(@Valid @RequestBody Check body){return phones.verify(body.verificationId(),body.firebaseIdToken(),null);}
    @PostMapping("/api/users/me/phone-verifications")
    public PhoneVerificationService.Challenge accountStart(@Valid @RequestBody AccountStart body,HttpServletRequest request){
        var actor=current.get();
        if(body.purpose().equals("VERIFY_PHONE")&&!actor.getPhoneNumber().equals(body.phoneNumber()))
            throw new vn.thoxay.exception.ApiException(org.springframework.http.HttpStatus.BAD_REQUEST,"Chỉ xác minh số điện thoại đang đăng nhập.");
        return phones.start(body.phoneNumber(),body.purpose(),actor.getId(),request.getRemoteAddr());
    }
    @PostMapping("/api/users/me/phone-verifications/check")
    public PhoneVerificationService.Challenge accountVerify(@Valid @RequestBody Check body){return phones.verify(body.verificationId(),body.firebaseIdToken(),current.get().getId());}
}
