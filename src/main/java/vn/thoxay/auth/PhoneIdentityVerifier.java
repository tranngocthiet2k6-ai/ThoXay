package vn.thoxay.auth;
import java.time.Instant;
/** Verify identity-provider evidence; no client-supplied success flag is trusted. */
public interface PhoneIdentityVerifier {
    record Identity(String uid,Instant authenticatedAt) { }
    default void requireConfigured() { }
    Identity verify(String idToken,String e164Phone);
}
