package vn.thoxay;

import org.junit.jupiter.api.Test;
import vn.thoxay.auth.*;
import vn.thoxay.exception.ApiException;
import java.time.*;
import java.util.Optional;
import static org.assertj.core.api.Assertions.*;
import static org.mockito.Mockito.*;

class PhoneProofFreshnessTest {
    @Test void oldFutureAndReplayedFirebaseAssertionsAreRejected() {
        var now=Instant.parse("2030-01-01T00:00:00Z");
        var rows=mock(PhoneVerificationRepository.class);var gateway=mock(PhoneIdentityVerifier.class);
        var service=new PhoneVerificationService(rows,gateway,mock(AuthRateLimiter.class),Clock.fixed(now,ZoneOffset.UTC));
        var row=new PhoneVerification();row.setCreatedAt(now);row.setExpiresAt(now.plusSeconds(600));row.setPhoneNumber("0901234567");row.setPurpose("REGISTER");
        when(rows.locked(row.getId())).thenReturn(Optional.of(row));
        when(gateway.verify("token","+84901234567")).thenReturn(new PhoneIdentityVerifier.Identity("uid",now.minusSeconds(31)));
        assertThatThrownBy(()->service.verify(row.getId(),"token",null)).isInstanceOf(ApiException.class);
        when(gateway.verify("token","+84901234567")).thenReturn(new PhoneIdentityVerifier.Identity("uid",now.plusSeconds(31)));
        assertThatThrownBy(()->service.verify(row.getId(),"token",null)).isInstanceOf(ApiException.class);
        when(gateway.verify("token","+84901234567")).thenReturn(new PhoneIdentityVerifier.Identity("uid",now));
        when(rows.existsByTokenHash(anyString())).thenReturn(true);
        assertThatThrownBy(()->service.verify(row.getId(),"token",null)).isInstanceOf(ApiException.class);
        assertThat(row.getVerifiedAt()).isNull();
    }
}
