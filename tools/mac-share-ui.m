#import <AppKit/AppKit.h>

typedef void (*ShareSelectionCallback)(const char *json, void *context);

@interface SefirahSharePicker : NSObject <NSWindowDelegate>
@property(nonatomic, strong) NSPanel *panel;
@property(nonatomic, strong) NSMutableArray<NSButton *> *choices;
@property(nonatomic, strong) NSArray<NSDictionary *> *devices;
@property(nonatomic, strong) NSTextField *hint;
@property(nonatomic) ShareSelectionCallback callback;
@property(nonatomic) void *context;
- (void)finish:(NSArray<NSString *> *)selected;
@end

static SefirahSharePicker *activePicker;
static NSString *Localized(NSString *english, NSString *chinese)
{
    return [NSLocale.preferredLanguages.firstObject hasPrefix:@"zh"] ? chinese : english;
}

@implementation SefirahSharePicker
- (void)send:(id)sender
{
    (void)sender;
    NSMutableArray<NSString *> *ids = [NSMutableArray array];
    for (NSUInteger i = 0; i < self.choices.count; i++)
        if (self.choices[i].state == NSControlStateValueOn) [ids addObject:self.devices[i][@"id"]];
    if (ids.count == 0) {
        self.hint.stringValue = Localized(@"Select at least one device.", @"请至少选择一个设备。");
        return;
    }
    [self finish:ids];
}
- (void)cancel:(id)sender { (void)sender; [self finish:@[]]; }
- (BOOL)windowShouldClose:(NSWindow *)sender { (void)sender; [self finish:@[]]; return NO; }
- (void)finish:(NSArray<NSString *> *)selected
{
    if (self.callback == NULL) return;
    NSData *json = [NSJSONSerialization dataWithJSONObject:selected options:0 error:NULL];
    NSString *text = [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
    ShareSelectionCallback callback = self.callback;
    self.callback = NULL;
    self.panel.delegate = nil;
    [self.panel close];
    callback(text.UTF8String ?: "[]", self.context);
    activePicker = nil;
}
@end

void sefirah_macos_share_select(const char *requestJSON, ShareSelectionCallback callback, void *context)
{
    NSString *request = [NSString stringWithUTF8String:requestJSON];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (activePicker != nil) { callback("[]", context); return; }
        NSDictionary *data = [NSJSONSerialization JSONObjectWithData:[request dataUsingEncoding:NSUTF8StringEncoding]
                                                            options:0 error:NULL];
        NSArray<NSDictionary *> *devices = data[@"devices"] ?: @[];
        NSString *error = data[@"error"];
        SefirahSharePicker *picker = [SefirahSharePicker new];
        activePicker = picker;
        picker.callback = callback;
        picker.context = context;
        picker.devices = devices;
        picker.choices = [NSMutableArray array];
        CGFloat rowsHeight = MIN(devices.count * 36.0, 288.0);
        CGFloat height = 160 + rowsHeight;
        picker.panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 440, height)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
            backing:NSBackingStoreBuffered defer:NO];
        picker.panel.title = Localized(@"Send with Sefirah", @"通过 Sefirah 发送");
        picker.panel.floatingPanel = YES;
        picker.panel.hidesOnDeactivate = NO;
        picker.panel.releasedWhenClosed = NO;
        picker.panel.delegate = picker;
        NSView *view = picker.panel.contentView;
        NSString *heading = error != nil ? Localized(@"Could not share files", @"文件共享失败") : (devices.count > 0
            ? [NSString stringWithFormat:Localized(@"Choose devices to receive %@ file(s)", @"选择接收 %@ 个文件的设备"), data[@"fileCount"]]
            : Localized(@"No connected devices", @"没有已连接的设备"));
        NSTextField *title = [NSTextField wrappingLabelWithString:heading];
        title.font = [NSFont boldSystemFontOfSize:15];
        title.frame = NSMakeRect(20, height - 62, 400, 42);
        [view addSubview:title];

        if (devices.count > 0) {
            NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(20, 90, 400, rowsHeight)];
            scroll.hasVerticalScroller = devices.count > 8;
            scroll.drawsBackground = NO;
            NSView *list = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 380, devices.count * 36.0)];
            for (NSUInteger i = 0; i < devices.count; i++) {
                NSButton *choice = [NSButton checkboxWithTitle:devices[i][@"name"] target:nil action:NULL];
                choice.frame = NSMakeRect(4, (devices.count - i - 1) * 36.0 + 6, 370, 24);
                if (devices.count == 1) choice.state = NSControlStateValueOn;
                [list addSubview:choice];
                [picker.choices addObject:choice];
            }
            scroll.documentView = list;
            [view addSubview:scroll];
        }
        picker.hint = [NSTextField wrappingLabelWithString:error ?: (devices.count == 0
            ? Localized(@"Connect a paired device, then share the files again from Finder.",
                        @"请先连接一个已配对设备，再从 Finder 重新共享文件。") : @"")];
        picker.hint.frame = NSMakeRect(20, 49, 400, 36);
        [view addSubview:picker.hint];
        NSButton *cancel = [NSButton buttonWithTitle:devices.count > 0
            ? Localized(@"Cancel", @"取消") : Localized(@"Close", @"关闭") target:picker action:@selector(cancel:)];
        cancel.frame = NSMakeRect(devices.count > 0 ? 230 : 330, 12, 90, 30);
        cancel.keyEquivalent = @"\e";
        [view addSubview:cancel];
        if (devices.count > 0) {
            NSButton *send = [NSButton buttonWithTitle:Localized(@"Send", @"发送") target:picker action:@selector(send:)];
            send.frame = NSMakeRect(330, 12, 90, 30);
            send.keyEquivalent = @"\r";
            [view addSubview:send];
        }
        [picker.panel center];
        [picker.panel makeKeyAndOrderFront:nil];
        [picker.panel orderFrontRegardless];
        // Activate only the key picker. Do not unhide/show the Uno main window.
        [NSRunningApplication.currentApplication activateWithOptions:0];
    });
}
