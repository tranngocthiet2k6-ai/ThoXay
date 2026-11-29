package vn.thoxay;

import com.google.firebase.auth.FirebaseAuth;
import com.google.firebase.auth.FirebaseToken;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.ObjectProvider;
import vn.thoxay.auth.FirebasePhoneIdentityVerifier;
import vn.thoxay.exception.ApiException;
import java.util.Map;
import static org.assertj.core.api.Assertions.*;
import static org.mockito.Mockito.*;

class FirebasePhoneIdentityVerifierTest {
    @Test void requiresPhoneProviderMatchingNumberAndChecksRevocation() throws Exception {
        @SuppressWarnings("unchecked") ObjectProvider<FirebaseAuth> clients=mock(ObjectProvider.class);
        var auth=mock(FirebaseAuth.class);var token=mock(FirebaseToken.class);
        when(clients.getIfAvailable()).thenReturn(auth);when(clients.getObject()).thenReturn(auth);
        when(auth.verifyIdToken("signed-token",true)).thenReturn(token);when(token.getUid()).thenReturn("qa-uid");
        when(token.getClaims()).thenReturn(Map.of("firebase",Map.of("sign_in_provider","phone"),"phone_number","+84901234567","auth_time",1900000000L));
        var verifier=new FirebasePhoneIdentityVerifier(clients);
        assertThat(verifier.verify("signed-token","+84901234567").uid()).isEqualTo("qa-uid");
        verify(auth).verifyIdToken("signed-token",true);
        assertThatThrownBy(()->verifier.verify("signed-token","+84901234568")).isInstanceOf(ApiException.class);
        when(token.getClaims()).thenReturn(Map.of("firebase",Map.of("sign_in_provider","password"),"phone_number","+84901234567","auth_time",1900000000L));
        assertThatThrownBy(()->verifier.verify("signed-token","+84901234567")).isInstanceOf(ApiException.class);
        when(auth.verifyIdToken("signed-token",true)).thenThrow(new IllegalArgumentException("invalid signature"));
        assertThatThrownBy(()->verifier.verify("signed-token","+84901234567")).isInstanceOf(ApiException.class);
    }
}
