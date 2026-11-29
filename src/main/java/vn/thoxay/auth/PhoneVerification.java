package vn.thoxay.auth;
import jakarta.persistence.*;
import lombok.*;
import java.time.Instant;
import java.util.UUID;
@Entity @Table(name="phone_verifications") @Getter @Setter
public class PhoneVerification {
    @Id private UUID id=UUID.randomUUID();
    @Column(nullable=false,length=15) private String phoneNumber;
    @Column(nullable=false,length=30) private String purpose;
    private Long userId;
    @Column(nullable=false) private Instant createdAt;
    @Column(length=128) private String firebaseUid;
    @Column(length=64,unique=true) private String tokenHash;
    @Column(nullable=false) private Instant expiresAt;
    @Column(nullable=false) private int attempts;
    private Instant verifiedAt,consumedAt;
}
