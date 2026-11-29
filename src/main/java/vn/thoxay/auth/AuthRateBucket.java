package vn.thoxay.auth;
import jakarta.persistence.*;
import lombok.*;
import java.time.Instant;
@Entity @Table(name="auth_rate_buckets") @Getter @Setter
public class AuthRateBucket {
    @Id @Column(length=80) private String id;
    @Column(nullable=false) private Instant windowStart=Instant.EPOCH;
    @Column(nullable=false) private int attempts;
}
