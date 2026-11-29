package vn.thoxay.auth;
import lombok.RequiredArgsConstructor;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.*;
import vn.thoxay.exception.ApiException;
import java.time.*;
import java.util.*;
import static vn.thoxay.auth.AuthRateLimiter.Limit;

@Service @RequiredArgsConstructor
public class PhoneVerificationService {
    private final PhoneVerificationRepository verifications;
    private final PhoneIdentityVerifier gateway;
    private final AuthRateLimiter limits;
    private final Clock clock;
    @Value("${app.phone-verification.max-starts-per-hour:100}") private int maxStarts;
    public record Challenge(UUID verificationId,Instant expiresAt,int resendAfterSeconds) { }
    public static String phone(String input) {
        if(input==null||!input.matches("0[35789][0-9]{8}"))
            throw new ApiException(HttpStatus.BAD_REQUEST,"Nhập số di động Việt Nam gồm 10 chữ số, bắt đầu bằng 03, 05, 07, 08 hoặc 09.");
        return input;
    }
    @Transactional
    public Challenge start(String raw,String purpose,Long actor,String ip) {
        String phone=phone(raw);
        gateway.requireConfigured();
        if(!Set.of("REGISTER","RESET_PASSWORD","VERIFY_PHONE","CHANGE_PHONE").contains(purpose)
                ||(Set.of("VERIFY_PHONE","CHANGE_PHONE").contains(purpose)!=(actor!=null))) throw invalid();
        limits.permit(new Limit("sms-cooldown:"+phone,1,60),new Limit("sms-phone:"+phone,3,3600),
            new Limit("sms-ip:"+ip,20,3600),new Limit("sms-global",Math.max(1,maxStarts),3600));
        var row=new PhoneVerification();row.setPhoneNumber(phone);row.setPurpose(purpose);row.setUserId(actor);
        row.setCreatedAt(clock.instant());row.setExpiresAt(clock.instant().plusSeconds(600));
        verifications.saveAndFlush(row);return new Challenge(row.getId(),row.getExpiresAt(),60);
    }
    @Transactional(noRollbackFor=ApiException.class)
    public Challenge verify(UUID id,String firebaseIdToken,Long actor) {
        var row=verifications.locked(id).orElseThrow(this::invalid);
        requireUsable(row,actor);
        if(row.getVerifiedAt()!=null) return new Challenge(row.getId(),row.getExpiresAt(),60);
        if(row.getAttempts()>=5) throw new ApiException(HttpStatus.TOO_MANY_REQUESTS,"Đã nhập sai mã quá nhiều lần. Hãy yêu cầu mã mới.");
        row.setAttempts(row.getAttempts()+1);
        var identity=gateway.verify(firebaseIdToken,"+84"+row.getPhoneNumber().substring(1));
        if(identity.authenticatedAt().isBefore(row.getCreatedAt().minusSeconds(30))
            ||identity.authenticatedAt().isBefore(clock.instant().minusSeconds(300))
            ||identity.authenticatedAt().isAfter(clock.instant().plusSeconds(30))) throw invalid();
        String hash=vn.thoxay.service.NotificationService.hash(firebaseIdToken);
        if(verifications.existsByTokenHash(hash))throw invalid();
        row.setFirebaseUid(identity.uid());row.setTokenHash(hash);
        row.setVerifiedAt(clock.instant());row.setExpiresAt(clock.instant().plusSeconds(300));
        return new Challenge(row.getId(),row.getExpiresAt(),60);
    }
    @Transactional(propagation=Propagation.MANDATORY)
    public void consume(UUID id,String raw,String purpose,Long actor) {
        if(id==null) throw new ApiException(HttpStatus.BAD_REQUEST,"Cần xác minh OTP số điện thoại trước khi tiếp tục.");
        var row=verifications.locked(id).orElseThrow(this::invalid);requireUsable(row,actor);
        if(row.getVerifiedAt()==null||!row.getPhoneNumber().equals(phone(raw))||!row.getPurpose().equals(purpose)) throw invalid();
        row.setConsumedAt(clock.instant());
    }
    private void requireUsable(PhoneVerification row,Long actor) {
        if(!Objects.equals(row.getUserId(),actor)||row.getConsumedAt()!=null||!row.getExpiresAt().isAfter(clock.instant())) throw invalid();
    }
    private ApiException invalid(){return new ApiException(HttpStatus.BAD_REQUEST,"Mã xác minh không hợp lệ, đã dùng hoặc đã hết hạn. Hãy kiểm tra hoặc yêu cầu mã mới.");}
}
