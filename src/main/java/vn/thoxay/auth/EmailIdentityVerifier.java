package vn.thoxay.auth;

public interface EmailIdentityVerifier {
    record Identity(String uid, String email, long authenticatedAt) { }
    Identity verify(String token);
    boolean sessionValid(String uid, String email, long authenticatedAt);
}
