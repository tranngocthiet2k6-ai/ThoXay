package vn.thoxay;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.*;
import vn.thoxay.auth.*;
import java.util.UUID;
@TestConfiguration
public class PhoneVerificationFixtures {
    @Bean @Primary EmailIdentityVerifier testEmailGateway(java.time.Clock clock){return new EmailIdentityVerifier(){
        @Override public Identity verify(String token){
            if(token==null||!token.startsWith("qa-email:")||!token.contains("@"))throw new vn.thoxay.exception.ApiException(org.springframework.http.HttpStatus.UNAUTHORIZED,"Email proof rejected");
            var email=token.substring(9).toLowerCase(java.util.Locale.ROOT);
            return new Identity("qa:"+email,email,clock.instant().getEpochSecond());
        }
        @Override public boolean sessionValid(String uid,String email,long at){return at>0;}
    };}
    @Bean @Primary PhoneIdentityVerifier testPhoneGateway(java.time.Clock clock){return (token,phone)->{
        if(!token.startsWith("qa-verified:"))throw new vn.thoxay.exception.ApiException(org.springframework.http.HttpStatus.BAD_REQUEST,"Invalid test assertion");
        return new PhoneIdentityVerifier.Identity("qa:"+phone,clock.instant());
    };}
    static UUID proof(PhoneVerificationService phones,String phone,String purpose,Long user){
        var challenge=phones.start(phone,purpose,user,"test-"+phone);
        phones.verify(challenge.verificationId(),"qa-verified:"+UUID.randomUUID(),user);return challenge.verificationId();
    }
}
