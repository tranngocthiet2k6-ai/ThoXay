package vn.thoxay;

import com.google.firebase.auth.*;
import org.junit.jupiter.api.*;
import org.springframework.beans.factory.ObjectProvider;
import vn.thoxay.auth.FirebaseEmailIdentityVerifier;
import java.util.Map;
import static org.mockito.Mockito.*;
import static org.assertj.core.api.Assertions.*;

class FirebaseEmailIdentityVerifierTest {
    FirebaseAuth auth=mock(FirebaseAuth.class);
    FirebaseToken token=mock(FirebaseToken.class);
    FirebaseEmailIdentityVerifier verifier;
    @BeforeEach @SuppressWarnings("unchecked") void setup()throws Exception{
        ObjectProvider<FirebaseAuth> provider=mock(ObjectProvider.class);
        when(provider.getIfAvailable()).thenReturn(auth);
        verifier=new FirebaseEmailIdentityVerifier(provider);
        when(auth.verifyIdToken("proof",true)).thenReturn(token);
        when(token.isEmailVerified()).thenReturn(true);
        when(token.getUid()).thenReturn("firebase-uid");
        when(token.getEmail()).thenReturn("Worker@Example.COM");
        when(token.getClaims()).thenReturn(Map.of("firebase",Map.of("sign_in_provider","password"),"auth_time",2000));
    }
    @Test void verifiedPasswordIdentityIsNormalizedAndRevocationIsChecked()throws Exception{
        var identity=verifier.verify("proof");
        assertThat(identity.email()).isEqualTo("worker@example.com");
        assertThat(identity.uid()).isEqualTo("firebase-uid");
        verify(auth).verifyIdToken("proof",true);
    }
    @Test void unverifiedEmailAndPhoneOnlyIdentityCannotRegister(){
        when(token.isEmailVerified()).thenReturn(false);
        assertThatThrownBy(()->verifier.verify("proof")).isInstanceOf(vn.thoxay.exception.ApiException.class);
        when(token.isEmailVerified()).thenReturn(true);
        when(token.getClaims()).thenReturn(Map.of("firebase",Map.of("sign_in_provider","phone"),"auth_time",2000));
        assertThatThrownBy(()->verifier.verify("proof")).isInstanceOf(vn.thoxay.exception.ApiException.class);
    }
    @Test void passwordResetDisableAndEmailReplacementInvalidateBackendSession()throws Exception{
        var user=mock(UserRecord.class);when(auth.getUser("uid")).thenReturn(user);
        when(user.isEmailVerified()).thenReturn(true);when(user.getEmail()).thenReturn("worker@example.com");
        when(user.getTokensValidAfterTimestamp()).thenReturn(2_000_000L);
        assertThat(verifier.sessionValid("uid","worker@example.com",2000)).isTrue();
        assertThat(verifier.sessionValid("uid","worker@example.com",1999)).isFalse();
        when(user.isDisabled()).thenReturn(true);
        assertThat(verifier.sessionValid("uid","worker@example.com",2000)).isFalse();
        when(user.isDisabled()).thenReturn(false);
        assertThat(verifier.sessionValid("uid","someone@example.com",2000)).isFalse();
    }
}
