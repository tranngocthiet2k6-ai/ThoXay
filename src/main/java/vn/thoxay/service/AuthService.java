package vn.thoxay.service;

import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.authentication.*;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import vn.thoxay.dto.*;
import vn.thoxay.entity.*;
import vn.thoxay.exception.ApiException;
import vn.thoxay.exception.AccountLockedException;
import vn.thoxay.repository.UserRepository;
import vn.thoxay.security.JwtUtil;
import java.nio.charset.StandardCharsets;

@Service @RequiredArgsConstructor
public class AuthService {
    private final UserRepository users;
    private final BCryptPasswordEncoder encoder;
    private final AuthenticationManager manager;
    private final JwtUtil jwt;
    private final vn.thoxay.auth.PhoneVerificationService phones;
    private final vn.thoxay.repository.DeviceTokenRepository devices;
    private final vn.thoxay.security.CurrentUser current;
    private final jakarta.persistence.EntityManager em;
    private final vn.thoxay.auth.EmailIdentityVerifier emails;
    private final vn.thoxay.auth.FirebasePasswordClient passwords;

    @Transactional
    public AuthResponse register(RegisterRequest request) {
        if (request.password().getBytes(StandardCharsets.UTF_8).length > 72)
            throw new ApiException(HttpStatus.BAD_REQUEST, "Mật khẩu tối đa 72 byte UTF-8");
        if (users.existsByPhoneNumber(request.phoneNumber()))
            throw new ApiException(HttpStatus.CONFLICT, "Số điện thoại đã được đăng ký");
        var identity = emails.verify(request.firebaseIdToken());
        if (users.existsByEmail(identity.email()) || users.findByFirebaseUid(identity.uid()).isPresent())
            throw new ApiException(HttpStatus.CONFLICT, "Email đã có tài khoản. Hãy chuyển sang Đăng nhập.");
        vn.thoxay.auth.PhoneVerificationService.phone(request.phoneNumber());
        User user = new User(); user.setPhoneNumber(request.phoneNumber());
        user.setEmail(identity.email()); user.setEmailVerified(true); user.setFirebaseUid(identity.uid()); user.setFirebaseAuthTime(identity.authenticatedAt());
        user.setPhoneVerified(false);
        user.setPassword(encoder.encode(java.util.UUID.randomUUID().toString())); user.setFullName(request.fullName().trim());
        user.setRole(Role.valueOf(request.role()));
        user.setAvailable(false);
        // Legacy tokens have version 0; a recycled phone must never inherit one.
        user.setSecurityVersion(1);
        user.setCccdFrontImage(request.cccdFrontImage());
        user.setCccdBackImage(request.cccdBackImage());
        users.saveAndFlush(user);
        return response(user);
    }
    @Transactional public AuthResponse login(LoginRequest request) {
        var account = users.findByPhoneNumber(request.phoneNumber());
        if (account.isPresent()) {
            var user = account.get();
            if (!user.isActive()) throw new AccountLockedException();
            if (user.getEmail() != null) {
                var identity = emails.verify(passwords.signIn(user.getEmail(), request.password()));
                em.refresh(user,jakarta.persistence.LockModeType.PESSIMISTIC_WRITE);
                if (!user.isActive()) throw new AccountLockedException();
                if (!request.phoneNumber().equals(user.getPhoneNumber()) || !user.isEmailVerified()
                    || !identity.uid().equals(user.getFirebaseUid()) || !identity.email().equals(user.getEmail()))
                    throw new BadCredentialsException("Sai email, số điện thoại hoặc mật khẩu");
                user.setFirebaseAuthTime(identity.authenticatedAt());
                return response(user);
            }
        }
        try {
            manager.authenticate(new UsernamePasswordAuthenticationToken(request.phoneNumber(), request.password()));
        } catch (DisabledException e) {
            throw new AccountLockedException();
        }
        User user = users.findByPhoneNumber(request.phoneNumber()).orElseThrow();
        if (!user.isActive()) throw new AccountLockedException();
        return response(user);
    }
    @Transactional public AuthResponse emailLogin(String firebaseIdToken) {
        var identity = emails.verify(firebaseIdToken);
        var user = users.findByFirebaseUid(identity.uid()).orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "Email đã xác minh nhưng chưa có hồ sơ Thợ Xây. Hãy vào Đăng ký để điền thông tin và chọn vai trò."));
        em.refresh(user,jakarta.persistence.LockModeType.PESSIMISTIC_WRITE);
        if (!user.isActive()) throw new AccountLockedException();
        if (!identity.email().equals(user.getEmail()) || !user.isEmailVerified()) throw new BadCredentialsException("Email tài khoản không khớp");
        user.setFirebaseAuthTime(identity.authenticatedAt());
        return response(user);
    }
    public record ResetRequest(@jakarta.validation.constraints.NotBlank String phoneNumber,
        @jakarta.validation.constraints.NotNull java.util.UUID verificationId,
        @jakarta.validation.constraints.NotBlank @jakarta.validation.constraints.Size(min=8,max=72) String newPassword) {
        @Override public String toString(){return "PasswordReset[redacted]";}
    }
    @Transactional public void resetPassword(ResetRequest request) {
        String password=request.newPassword();
        if(password.getBytes(StandardCharsets.UTF_8).length>72||!password.matches("(?s).*[\\p{L}].*")||!password.matches("(?s).*[0-9].*"))
            throw new ApiException(HttpStatus.BAD_REQUEST,"Mật khẩu cần ít nhất 8 ký tự, có chữ và số, tối đa 72 byte UTF-8");
        var user=users.findByPhoneNumber(request.phoneNumber()).orElseThrow(()->new ApiException(HttpStatus.BAD_REQUEST,"Không thể khôi phục tài khoản này."));
        em.refresh(user,jakarta.persistence.LockModeType.PESSIMISTIC_WRITE);
        if(!user.isActive())throw new AccountLockedException();
        if(user.getEmail()!=null)throw new ApiException(HttpStatus.BAD_REQUEST,"Hãy khôi phục mật khẩu bằng email.");
        phones.consume(request.verificationId(),request.phoneNumber(),"RESET_PASSWORD",null);
        user.setPassword(encoder.encode(password));user.setSecurityVersion(user.getSecurityVersion()+1);user.setPhoneVerified(true);
        devices.deleteByUserId(user.getId());
    }
    @Transactional public AuthResponse verifyCurrentPhone(java.util.UUID verificationId) {
        var user=current.get();em.refresh(user,jakarta.persistence.LockModeType.PESSIMISTIC_WRITE);
        if(!user.isActive())throw new AccountLockedException();
        phones.consume(verificationId,user.getPhoneNumber(),"VERIFY_PHONE",user.getId());user.setPhoneVerified(true);
        return response(user);
    }
    private AuthResponse response(User user) {
        return AuthResponse.of(jwt.generateToken(user), jwt.expiresInSeconds(), user);
    }
}
