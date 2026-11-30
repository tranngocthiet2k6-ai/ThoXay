package vn.thoxay.controller;

import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import vn.thoxay.dto.*;
import vn.thoxay.service.AuthService;

@RestController @RequestMapping("/api/auth") @RequiredArgsConstructor
public class AuthController {
    private final AuthService auth;
    private final vn.thoxay.auth.AuthRateLimiter limits;
    @PostMapping("/register") @ResponseStatus(HttpStatus.CREATED)
    public AuthResponse register(@Valid @RequestBody RegisterRequest request,jakarta.servlet.http.HttpServletRequest http) {
        limits.permit(new vn.thoxay.auth.AuthRateLimiter.Limit("register-ip:"+http.getRemoteAddr(),10,3600));
        return auth.register(request);
    }
    public record EmailLoginRequest(@jakarta.validation.constraints.NotBlank @jakarta.validation.constraints.Size(max=8192) String firebaseIdToken) {
        @Override public String toString(){return "EmailLoginRequest[redacted]";}
    }
    @PostMapping("/email-login")
    public AuthResponse emailLogin(@Valid @RequestBody EmailLoginRequest request,jakarta.servlet.http.HttpServletRequest http) {
        limits.permit(new vn.thoxay.auth.AuthRateLimiter.Limit("email-login-ip:"+http.getRemoteAddr(),50,900));
        return auth.emailLogin(request.firebaseIdToken());
    }
    @PostMapping("/login")
    public AuthResponse login(@Valid @RequestBody LoginRequest request,jakarta.servlet.http.HttpServletRequest http) {
        limits.permit(new vn.thoxay.auth.AuthRateLimiter.Limit("login-phone:"+request.phoneNumber(),10,900),
            new vn.thoxay.auth.AuthRateLimiter.Limit("login-ip:"+http.getRemoteAddr(),50,900));
        return auth.login(request);
    }
    @PostMapping("/reset-password")
    public java.util.Map<String,Boolean> reset(@Valid @RequestBody AuthService.ResetRequest request){auth.resetPassword(request);return java.util.Map.of("reset",true);}
}
