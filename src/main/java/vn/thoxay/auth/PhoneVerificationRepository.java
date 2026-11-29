package vn.thoxay.auth;
import org.springframework.data.jpa.repository.*;
import jakarta.persistence.LockModeType;
import java.util.*;
public interface PhoneVerificationRepository extends JpaRepository<PhoneVerification,UUID> {
    boolean existsByTokenHash(String hash);
    @Lock(LockModeType.PESSIMISTIC_WRITE) @Query("select v from PhoneVerification v where v.id=:id")
    Optional<PhoneVerification> locked(UUID id);
}
