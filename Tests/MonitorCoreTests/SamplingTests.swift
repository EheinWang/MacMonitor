import Testing
@testable import MonitorCore

@Test func totalCPUIncludesNiceAndHandlesWrap() {
    let old = Ticks(user:.max,system:2,idle:10,nice:4)
    let new = Ticks(user:1,system:3,idle:16,nice:5)
    #expect(new.usage(since:old) == 40)
    #expect(old.usage(since:old) == nil)
}

@Test func trafficUsesElapsedTimeAndResets() {
    let old = Traffic(name:"en0",received:20,sent:10,time:100)
    let new = Traffic(name:"en0",received:220,sent:50,time:2_000_000_100)
    #expect(new.rates(since:old)?.down == 100)
    #expect(new.rates(since:old)?.up == 20)
    #expect(old.rates(since:old) == nil)
    #expect(Traffic(name:"en1",received:300,sent:200,time:999).rates(since:old) == nil)
    #expect(Traffic(name:"en0",received:0,sent:1,time:999).rates(since:old) == nil)
}
