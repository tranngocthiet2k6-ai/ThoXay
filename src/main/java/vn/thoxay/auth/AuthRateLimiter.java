package vn.thoxay.auth;
import lombok.RequiredArgsConstructor;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.*;
import vn.thoxay.exception.ApiException;
import vn.thoxay.service.NotificationService;
import java.time.*;
import java.util.*;

/** Persistent counters shared by all backend instances; guard lock covers only the short quota update. */
@Service @RequiredArgsConstructor
public class AuthRateLimiter {
    private final AuthRateBucketRepository buckets;
    private final Clock clock;
    public record Limit(String key,int count,int seconds) { }
    @EventListener(ApplicationReadyEvent.class) @Transactional
    public void initialize() {
        if(!buckets.existsById("guard")){var row=new AuthRateBucket();row.setId("guard");buckets.saveAndFlush(row);}
    }
    @Transactional(propagation=Propagation.REQUIRES_NEW)
    public void permit(Limit... limits) {
        buckets.guard().orElseThrow(()->new ApiException(HttpStatus.SERVICE_UNAVAILABLE,"Hệ thống đang khởi động, vui lòng thử lại."));
        var now=clock.instant();var updates=new ArrayList<AuthRateBucket>();
        for(var limit:limits) {
            String id=NotificationService.hash(limit.key());
            var row=buckets.findById(id).orElseGet(()->{var b=new AuthRateBucket();b.setId(id);return b;});
            if(!now.isBefore(row.getWindowStart().plusSeconds(limit.seconds()))){row.setWindowStart(now);row.setAttempts(0);}
            if(row.getAttempts()>=limit.count()) throw new ApiException(HttpStatus.TOO_MANY_REQUESTS,"Bạn thao tác quá nhanh. Vui lòng chờ trước khi thử lại.");
            row.setAttempts(row.getAttempts()+1);updates.add(row);
        }
        buckets.saveAll(updates);buckets.removeExpired(now.minusSeconds(172800));
    }
}
