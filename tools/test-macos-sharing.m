// Native smoke host: lists system share services or invokes Sefirah for a file.
// Build as a signed temporary executable; --share submits a real transfer.
#import <AppKit/AppKit.h>

@interface ShareProbe : NSObject <NSSharingServiceDelegate>
@property(nonatomic, strong) NSSharingService *service;
@property(nonatomic) BOOL finished;
@property(nonatomic) BOOL success;
@end
@implementation ShareProbe
- (void)sharingService:(NSSharingService *)service didShareItems:(NSArray *)items
{
    (void)service; (void)items;
    self.finished = YES;
    self.success = YES;
    NSLog(@"Sefirah extension completed the handoff.");
}
- (void)sharingService:(NSSharingService *)service didFailToShareItems:(NSArray *)items error:(NSError *)error
{
    (void)service; (void)items;
    self.finished = YES;
    NSLog(@"Sharing failed: %@", error);
}
@end

int main(int argc, const char *argv[])
{
    @autoreleasepool {
        if (argc != 3 || (strcmp(argv[1], "--list") != 0 && strcmp(argv[1], "--share") != 0)) {
            fprintf(stderr, "Usage: test-macos-sharing --list|--share <existing-file>\n");
            return 2;
        }
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        NSURL *file = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[2]]];
        NSArray *items = @[file];
        // Enumeration is intentionally used by this diagnostic host. Production
        // invocation comes from Finder's system share picker.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        NSArray<NSSharingService *> *services = [NSSharingService sharingServicesForItems:items];
#pragma clang diagnostic pop
        ShareProbe *probe = [ShareProbe new];
        for (NSSharingService *service in services) {
            NSLog(@"Share service: %@", service.title);
            if ([service.title isEqualToString:@"Sefirah"]) probe.service = service;
        }
        if (probe.service == nil) { NSLog(@"Sefirah is absent from the system sharing services."); return 1; }
        if (strcmp(argv[1], "--list") == 0) return 0;
        probe.service.delegate = probe;
        [probe.service performWithItems:items];
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:55];
        while (!probe.finished && deadline.timeIntervalSinceNow > 0)
            [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
        if (!probe.finished) NSLog(@"Timed out waiting for the extension handoff.");
        return probe.success ? 0 : 1;
    }
}
