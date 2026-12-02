#import <NetworkExtension/NetworkExtension.h>
#import <Security/Security.h>
#import <netinet/in.h>

@interface ClaudeUDPFilter : NEFilterDataProvider
@end

@implementation ClaudeUDPFilter
- (void)startFilterWithCompletionHandler:(void (^)(NSError *))completion {
    completion(nil);
}

- (NEFilterNewFlowVerdict *)handleNewFlow:(NEFilterFlow *)flow {
    if (![flow isKindOfClass:NEFilterSocketFlow.class] ||
        flow.direction != NETrafficDirectionOutbound ||
        ((NEFilterSocketFlow *)flow).socketProtocol != IPPROTO_UDP ||
        !flow.sourceAppAuditToken) return NEFilterNewFlowVerdict.allowVerdict;
    NSDictionary *attributes = @{(__bridge NSString *)kSecGuestAttributeAudit: flow.sourceAppAuditToken};
    SecCodeRef code = NULL;
    if (SecCodeCopyGuestWithAttributes(NULL, (__bridge CFDictionaryRef)attributes, 0, &code))
        return NEFilterNewFlowVerdict.allowVerdict;
    static SecRequirementRef requirement;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        SecRequirementCreateWithString(CFSTR("anchor apple generic and certificate leaf[subject.OU] = Q6L2SF6YDW and (identifier \"com.anthropic.claudefordesktop\" or identifier \"com.anthropic.claudefordesktop.helper\")"), 0, &requirement);
    });
    BOOL matches = requirement && SecCodeCheckValidity(code, 0, requirement) == errSecSuccess;
    CFRelease(code);
    return matches ? NEFilterNewFlowVerdict.dropVerdict : NEFilterNewFlowVerdict.allowVerdict;
}
@end

int main(void) {
    @autoreleasepool {
        [NEProvider startSystemExtensionMode];
        dispatch_main();
    }
}
