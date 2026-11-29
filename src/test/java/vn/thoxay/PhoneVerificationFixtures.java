package vn.thoxay;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.*;
import vn.thoxay.auth.*;
import java.util.UUID;
@TestConfiguration
public class PhoneVerificationFixtures {
    @Bean @Primary PhoneIdentityVerifier testPhoneGateway(java.time.Clock clock){return (token,phone)->{
        if(!token.startsWith("qa-verified:"))throw new vn.thoxay.exception.ApiException(org.springframework.http.HttpStatus.BAD_REQUEST,"Invalid test assertion");
        return new PhoneIdentityVerifier.Identity("qa:"+phone,clock.instant());
    };}
    static UUID proof(PhoneVerificationService phones,String phone,String purpose,Long user){
        var challenge=phones.start(phone,purpose,user,"test-"+phone);
        phones.verify(challenge.verificationId(),"qa-verified:"+UUID.randomUUID(),user);return challenge.verificationId();
    }
}
