package vn.thoxay.security;

import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.io.Decoders;
import io.jsonwebtoken.security.Keys;
import javax.crypto.SecretKey;
import java.util.Date;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

@Component
public class JwtUtil {
    private final SecretKey key;
    private final long expirationMs;
    public JwtUtil(@Value("${app.jwt.secret}") String secret,
                   @Value("${app.jwt.expiration-ms}") long expirationMs) {
        key = Keys.hmacShaKeyFor(Decoders.BASE64.decode(secret));
        this.expirationMs = expirationMs;
    }
    public String generateToken(String phone) {
        return generateToken(phone, 0);
    }
    public String generateToken(String phone, long version) {
        return generateToken(phone, version, null);
    }
    public String generateToken(String phone, long version, Long userId) {
        return generateToken(phone,version,userId,null);
    }
    public String generateToken(vn.thoxay.entity.User user) {
        return generateToken(user.getPhoneNumber(),user.getSecurityVersion(),user.getId(),user.getFirebaseAuthTime());
    }
    private String generateToken(String phone,long version,Long userId,Long firebaseAuthTime) {
        return Jwts.builder().subject(phone).claim("sv", version).claim("uid", userId).claim("fa",firebaseAuthTime).issuedAt(new Date())
            .expiration(new Date(System.currentTimeMillis() + expirationMs)).signWith(key).compact();
    }
    public String extractPhone(String token) {
        return Jwts.parser().verifyWith(key).build().parseSignedClaims(token).getPayload().getSubject();
    }
    public long expiresInSeconds() { return expirationMs / 1000; }
    public long firebaseAuthTime(String token) {
        Number time=Jwts.parser().verifyWith(key).build().parseSignedClaims(token).getPayload().get("fa",Number.class);
        return time==null?0:time.longValue();
    }
    public long securityVersion(String token) {
        Number version = Jwts.parser().verifyWith(key).build().parseSignedClaims(token).getPayload().get("sv", Number.class);
        return version == null ? 0 : version.longValue();
    }
    public boolean belongsTo(String token, Long userId) {
        Number id = Jwts.parser().verifyWith(key).build().parseSignedClaims(token).getPayload().get("uid", Number.class);
        return id == null || id.longValue() == userId;
    }
}
