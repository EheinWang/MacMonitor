// Apple Silicon read-only telemetry. CLPC descriptors adapted from macmon 0.12.3,
// sensor selection from Stats 3.1.5. See ThirdParty for notices.
#import "Hardware.h"
#import <Foundation/Foundation.h>
#import <IOKit/IOKitLib.h>
#import <dlfcn.h>
#import <sys/sysctl.h>

typedef struct {
    uint32_t key;
    uint8_t version[6];
    uint16_t limitVersion, limitLength;
    uint32_t limits[3];
    struct { uint32_t size, type; uint8_t attributes; } info;
    uint8_t result, status, command;
    uint32_t parameter;
    uint8_t data[32];
} SMCRequest;
_Static_assert(sizeof(SMCRequest) == 80, "SMC ABI");

static const char *cpuKeys[] = {"Tp00","Tp04","Tp08","Tp0C","Tp0G","Tp0K",
    "Tp0O","Tp0R","Tp0U","Tp0X","Tp0a","Tp0d","Tp0g","Tp0j","Tp0m","Tp0p","Tp0u","Tp0y"};
static const char *gpuKeys[] = {"Tg0U","Tg0X","Tg0d","Tg0g","Tg0j","Tg1Y","Tg1c","Tg1g"};
#define COUNT(a) (sizeof(a)/sizeof((a)[0]))

struct HardwareReader {
    io_connect_t smc;
    io_service_t gpu;
    SMCRequest cpu[COUNT(cpuKeys)], graphics[COUNT(gpuKeys)], total;
    void *library;
    CFDictionaryRef (*all)(uint64_t,uint64_t);
    CFTypeRef (*subscribe)(void *,CFMutableDictionaryRef,CFMutableDictionaryRef *,uint64_t,CFTypeRef);
    CFDictionaryRef (*sample)(CFTypeRef,CFMutableDictionaryRef,CFTypeRef);
    CFDictionaryRef (*delta)(CFDictionaryRef,CFDictionaryRef,CFTypeRef);
    CFStringRef (*group)(CFDictionaryRef);
    CFStringRef (*name)(CFDictionaryRef);
    CFStringRef (*unit)(CFDictionaryRef);
    int64_t (*value)(CFDictionaryRef,int32_t);
    CFTypeRef subscription;
    CFMutableDictionaryRef channels;
    CFDictionaryRef previous;
    uint64_t time;
};

static bool callSMC(io_connect_t smc, SMCRequest *req, SMCRequest *out) {
    size_t size = sizeof(*out);
    return smc && IOConnectCallStructMethod(smc,2,req,sizeof(*req),out,&size)==KERN_SUCCESS
        && size==sizeof(*out) && !out->result;
}

static SMCRequest sensor(io_connect_t smc, const char *key) {
    SMCRequest req = {.command=9}, reply = {0};
    for (int i=0;i<4;i++) req.key = (req.key<<8) | key[i];
    if (!callSMC(smc,&req,&reply) || reply.info.size!=4 || reply.info.type!=0x666c7420)
        return (SMCRequest){0}; // Only "flt " sensors on this hardware.
    req.info = reply.info;
    req.command = 5;
    return req;
}

static double readSMC(io_connect_t smc, SMCRequest *req) {
    SMCRequest out = {0};
    if (!req->key || !callSMC(smc,req,&out)) return NAN;
    float v;
    memcpy(&v,out.data,sizeof(v));
    return isfinite(v) && v>0 ? v : NAN;
}

static double hottest(io_connect_t smc, SMCRequest *requests, size_t n) {
    double result = NAN;
    for (size_t i=0;i<n;i++) {
        double v = readSMC(smc,&requests[i]);
        if (v>=10 && v<=120) result = fmax(result,v);
    }
    return result;
}

static io_service_t service(const char *name) {
    return IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(name));
}

static void addCLPC(NSMutableArray *channels) {
    if (NSProcessInfo.processInfo.operatingSystemVersion.majorVersion != 27) return;
    io_service_t clpc = service("AppleCLPC");
    if (!clpc) return;
    uint64_t driver = 0;
    NSString *bundle = CFBridgingRelease(IORegistryEntryCreateCFProperty(clpc, CFSTR("CFBundleIdentifier"),NULL,0));
    kern_return_t status = IORegistryEntryGetRegistryEntryID(clpc,&driver);
    IOObjectRelease(clpc);
    if (status || ![bundle isEqualToString:@"com.apple.driver.AppleT8142CLPC"]) return;
    // Channel index in high 32 bits, aggregate counter key in low 32 bits.
    uint64_t ids[] = {(16ULL<<32)|0x43708744, (25ULL<<32)|0x6a010933};
    NSArray *names = @[@"CPU Energy",@"GPU Energy"];
    for (int i=0;i<2;i++) {
        NSDictionary *descriptor = @{
            @"DriverID":@(driver), @"DriverName":@"AppleCLPC",
            @"IOReportGroupName":@"CLPC", @"IOReportSubGroupName":@"Energy Counters",
            @"IOReportChannelInfo":@{@"IOReportChannelUnit":@((3LL<<56)|(118LL<<32))},
            @"LegendChannel":@[@(ids[i]), @((1LL<<32)|(2LL<<16)|1), names[i]]
        };
        [channels addObject:[NSMutableDictionary dictionaryWithDictionary:descriptor]];
    }
}

static void setupReports(HardwareReader *r) {
    r->library = dlopen("/usr/lib/libIOReport.dylib",RTLD_LOCAL | RTLD_LAZY);
    if (!r->library) return;
#define LOAD(member, symbol) if (!(r->member = dlsym(r->library,#symbol))) return
    LOAD(all,IOReportCopyAllChannels);
    LOAD(subscribe,IOReportCreateSubscription);
    LOAD(sample,IOReportCreateSamples);
    LOAD(delta,IOReportCreateSamplesDelta);
    LOAD(group,IOReportChannelGetGroup);
    LOAD(name,IOReportChannelGetChannelName);
    LOAD(unit,IOReportChannelGetUnitLabel);
    LOAD(value,IOReportSimpleGetIntegerValue);
#undef LOAD
    NSDictionary *all = CFBridgingRelease(r->all(0,0));
    if (!all) return;
    NSMutableDictionary *request = [NSMutableDictionary dictionaryWithDictionary:all];
    NSMutableArray *selected = [NSMutableArray array];
    for (NSDictionary *d in all[@"IOReportChannels"]) {
        CFDictionaryRef c = (__bridge CFDictionaryRef)d;
        if (![(__bridge NSString *)r->group(c) isEqualToString:@"Energy Model"]) continue;
        NSString *name = (__bridge NSString *)r->name(c);
        if ([name isEqualToString:@"CPU Energy"] || [name isEqualToString:@"GPU Energy"])
            [selected addObject:d];
    }
    addCLPC(selected);
    if (!selected.count) return;
    request[@"IOReportChannels"] = selected;
    r->subscription = r->subscribe(NULL,(__bridge CFMutableDictionaryRef)request,&r->channels,0,NULL);
}

static void power(HardwareReader *r, HardwareSample *out) {
    if (!r->subscription || !r->channels) return;
    CFDictionaryRef sample = r->sample(r->subscription,r->channels,NULL);
    uint64_t now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
    if (sample && r->previous && now>r->time) {
        NSDictionary *delta = CFBridgingRelease(r->delta(r->previous,sample,NULL));
        for (NSDictionary *d in delta[@"IOReportChannels"]) {
            CFDictionaryRef c = (__bridge CFDictionaryRef)d;
            NSString *name = (__bridge NSString *)r->name(c);
            NSString *unit = (__bridge NSString *)r->unit(c);
            bool clpc = [(__bridge NSString *)r->group(c) isEqualToString:@"CLPC"];
            int64_t value = r->value(c,0);
            if (value<0) continue;
            double factor = [unit isEqualToString:@"nJ"] ? 1 : [unit isEqualToString:@"uJ"] ? 1e3 :
                            [unit isEqualToString:@"mJ"] ? 1e6 : NAN;
            double watts = value*factor/(now-r->time);
            if (!isfinite(watts)) continue;
            if ([name isEqualToString:@"CPU Energy"] && !out->cpuCLPC) {
                out->cpuWatts=watts; out->cpuCLPC=clpc;
            } else if ([name isEqualToString:@"GPU Energy"] && !out->gpuCLPC) {
                out->gpuWatts=watts; out->gpuCLPC=clpc;
            }
        }
    }
    if (r->previous) CFRelease(r->previous);
    r->previous=sample; r->time=now;
}

HardwareReader *hardwareOpen(void) {
    HardwareReader *r = calloc(1,sizeof(*r));
    if (!r) return NULL;
    r->gpu = service("IOAccelerator");
    io_service_t smc = service("AppleSMCKeysEndpoint");
    if (smc) {
        IOServiceOpen(smc,mach_task_self(),0,&r->smc);
        IOObjectRelease(smc);
        r->total=sensor(r->smc,"PSTR");
        char chip[128]={0};
        size_t len=sizeof(chip);
        if (!sysctlbyname("machdep.cpu.brand_string",chip,&len,NULL,0) && strstr(chip,"Apple M5")) {
            for (int i=0;i<COUNT(cpuKeys);i++) r->cpu[i]=sensor(r->smc,cpuKeys[i]);
            for (int i=0;i<COUNT(gpuKeys);i++) r->graphics[i]=sensor(r->smc,gpuKeys[i]);
        }
    }
    setupReports(r);
    return r;
}

HardwareSample hardwareRead(HardwareReader *r) {
    HardwareSample s = {NAN,NAN,NAN,NAN,NAN,NAN,false,false};
    if (!r) return s;
    @autoreleasepool {
        power(r,&s);
        s.cpuTemp=hottest(r->smc,r->cpu,COUNT(r->cpu));
        s.gpuTemp=hottest(r->smc,r->graphics,COUNT(r->graphics));
        s.systemWatts=readSMC(r->smc,&r->total);
        if (r->gpu) {
            NSDictionary *stats = CFBridgingRelease(IORegistryEntryCreateCFProperty(r->gpu,CFSTR("PerformanceStatistics"),NULL,0));
            NSNumber *v=stats[@"Device Utilization %"] ?: stats[@"GPU Activity(%)"];
            if (v) s.gpuPercent=fmin(100,fmax(0,v.doubleValue));
        }
    }
    return s;
}

void hardwareClose(HardwareReader *r) {
    if (!r) return;
    if (r->previous) CFRelease(r->previous);
    if (r->subscription) CFRelease(r->subscription);
    if (r->channels) CFRelease(r->channels);
    if (r->library) dlclose(r->library);
    if (r->smc) IOServiceClose(r->smc);
    if (r->gpu) IOObjectRelease(r->gpu);
    free(r);
}
