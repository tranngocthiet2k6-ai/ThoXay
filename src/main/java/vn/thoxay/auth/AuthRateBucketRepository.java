package vn.thoxay.auth;
import org.springframework.data.jpa.repository.*;
import jakarta.persistence.LockModeType;
import java.time.Instant;
import java.util.Optional;
public interface AuthRateBucketRepository extends JpaRepository<AuthRateBucket,String> {
    @Lock(LockModeType.PESSIMISTIC_WRITE) @Query("select b from AuthRateBucket b where b.id='guard'")
    Optional<AuthRateBucket> guard();
    @Modifying @Query("delete from AuthRateBucket b where b.id<>'guard' and b.windowStart<:before")
    int removeExpired(Instant before);
}
