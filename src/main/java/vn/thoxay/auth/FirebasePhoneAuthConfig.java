package vn.thoxay.auth;
import com.google.auth.oauth2.GoogleCredentials;
import com.google.firebase.*;
import com.google.firebase.auth.FirebaseAuth;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.*;

@Configuration @ConditionalOnProperty(name="app.firebase-auth.enabled",havingValue="true")
public class FirebasePhoneAuthConfig {
    @Bean(name="phoneIdentityApp",destroyMethod="delete")
    FirebaseApp phoneIdentityApp(@Value("${app.firebase-auth.project-id}") String projectId)throws Exception{
        if(projectId.isBlank())throw new IllegalStateException("FIREBASE_AUTH_PROJECT_ID is required for phone authentication");
        return FirebaseApp.initializeApp(FirebaseOptions.builder().setProjectId(projectId)
            .setCredentials(GoogleCredentials.getApplicationDefault()).setConnectTimeout(5000).setReadTimeout(5000).build(),"thoxay-phone-auth");
    }
    @Bean FirebaseAuth phoneIdentityAuth(@org.springframework.beans.factory.annotation.Qualifier("phoneIdentityApp") FirebaseApp app){return FirebaseAuth.getInstance(app);}
}
