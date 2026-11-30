package vn.thoxay.security;

import io.jsonwebtoken.JwtException;
import jakarta.servlet.*;
import jakarta.servlet.http.*;
import lombok.RequiredArgsConstructor;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.core.userdetails.UsernameNotFoundException;
import org.springframework.security.web.authentication.WebAuthenticationDetailsSource;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;
import java.io.IOException;
import java.util.Map;
import com.fasterxml.jackson.databind.ObjectMapper;
import vn.thoxay.exception.AccountLockedException;

@Component @RequiredArgsConstructor
public class JwtAuthenticationFilter extends OncePerRequestFilter {
    private final JwtUtil jwt;
    private final CustomUserDetailsService users;
    private final ObjectMapper json;
    private final vn.thoxay.auth.EmailIdentityVerifier emails;

    @Override protected boolean shouldNotFilter(HttpServletRequest request) {
        String path = request.getRequestURI().substring(request.getContextPath().length());
        return !path.startsWith("/api/") || path.startsWith("/api/auth/");
    }
    @Override protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response,
                                               FilterChain chain) throws ServletException, IOException {
        String header = request.getHeader("Authorization");
        if (header != null && header.startsWith("Bearer ")) {
            try {
                var user = users.loadUserByUsername(jwt.extractPhone(header.substring(7)));
                if (!user.isEnabled()) {
                    SecurityContextHolder.clearContext();
                    response.setStatus(HttpServletResponse.SC_FORBIDDEN);
                    response.setContentType("application/json;charset=UTF-8");
                    json.writeValue(response.getWriter(), Map.of("status", 403,
                        "code", AccountLockedException.CODE, "message", AccountLockedException.MESSAGE));
                    return;
                }
                if (user instanceof CustomUserDetailsService.AccountDetails account &&
                    (account.securityVersion() != jwt.securityVersion(header.substring(7)) || !jwt.belongsTo(header.substring(7), account.userId))) {
                    throw new IllegalArgumentException("Phiên đăng nhập đã bị thu hồi");
                }
                var authentication = new UsernamePasswordAuthenticationToken(user, null, user.getAuthorities());
                if (user instanceof CustomUserDetailsService.AccountDetails account && account.firebaseUid != null
                    && !emails.sessionValid(account.firebaseUid,account.email,jwt.firebaseAuthTime(header.substring(7))))
                    throw new IllegalArgumentException("Phiên đăng nhập đã bị thu hồi");
                authentication.setDetails(new WebAuthenticationDetailsSource().buildDetails(request));
                SecurityContextHolder.getContext().setAuthentication(authentication);
            } catch (vn.thoxay.exception.ApiException e) {
                response.setStatus(e.getStatus().value());response.setContentType("application/json;charset=UTF-8");
                json.writeValue(response.getWriter(),Map.of("status",e.getStatus().value(),"message",e.getMessage()));return;
            } catch (JwtException | IllegalArgumentException | UsernameNotFoundException e) {
                SecurityContextHolder.clearContext();
            }
        }
        chain.doFilter(request, response);
    }
}
