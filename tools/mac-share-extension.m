#import <AppKit/AppKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

// The extension owns only preparation. Connections, private keys, device choice
// and the transfer itself remain in the containing .NET application.
@interface SefirahShareController : NSViewController
@property(nonatomic, strong) NSTextField *statusLabel;
@property(nonatomic, strong) NSButton *cancelButton;
@property(nonatomic, strong) NSURL *requestDirectory;
@property(nonatomic, strong) NSURL *manifestURL;
@property(nonatomic, strong) NSURL *launchMarkerURL;
@property(nonatomic) BOOL started;
@property(nonatomic) BOOL cancelled;
@property(nonatomic) BOOL committed;
@end

static NSError *ShareError(NSString *message)
{
    return [NSError errorWithDomain:@"com.castle.sefirah.share" code:1
                          userInfo:@{NSLocalizedDescriptionKey: message}];
}

static BOOL Chinese(void)
{
    return [NSLocale.preferredLanguages.firstObject hasPrefix:@"zh"];
}

static NSString *Text(NSString *english, NSString *chinese)
{
    return Chinese() ? chinese : english;
}

@implementation SefirahShareController
- (void)loadView
{
    self.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 400, 130)];
    self.statusLabel = [NSTextField wrappingLabelWithString:
        Text(@"Preparing files for Sefirah…", @"正在为 Sefirah 准备文件…")];
    self.statusLabel.frame = NSMakeRect(20, 50, 360, 60);
    [self.view addSubview:self.statusLabel];
    self.cancelButton = [NSButton buttonWithTitle:Text(@"Cancel", @"取消")
                                         target:self action:@selector(cancel:)];
    self.cancelButton.frame = NSMakeRect(290, 12, 90, 30);
    [self.view addSubview:self.cancelButton];
}

- (void)viewDidAppear
{
    [super viewDidAppear];
    if (self.started) return;
    self.started = YES;
    NSMutableArray<NSItemProvider *> *providers = [NSMutableArray array];
    for (NSExtensionItem *item in self.extensionContext.inputItems) {
        for (NSItemProvider *provider in item.attachments) {
            if (![provider hasItemConformingToTypeIdentifier:UTTypeFileURL.identifier]) {
                [self fail:ShareError(Text(@"Please select files in Finder.", @"请在 Finder 中选择普通文件。"))];
                return;
            }
            [providers addObject:provider];
        }
    }
    if (providers.count == 0 || providers.count > 100) {
        [self fail:ShareError(Text(@"Select between 1 and 100 files.", @"请选择 1 到 100 个文件。"))];
        return;
    }

    NSURL *group = [NSFileManager.defaultManager containerURLForSecurityApplicationGroupIdentifier:
        @"group.com.castle.sefirah"];
    if (group == nil) {
        [self fail:ShareError(Text(@"The Sefirah shared folder is unavailable.", @"无法访问 Sefirah 共享暂存区。"))];
        return;
    }
    NSURL *inbox = [group URLByAppendingPathComponent:@"ShareInbox" isDirectory:YES];
    NSString *requestID = NSUUID.UUID.UUIDString.lowercaseString;
    self.requestDirectory = [inbox URLByAppendingPathComponent:requestID isDirectory:YES];
    self.manifestURL = [inbox URLByAppendingPathComponent:[requestID stringByAppendingString:@".json"]];
    self.launchMarkerURL = [inbox URLByAppendingPathComponent:[requestID stringByAppendingString:@".launch"]];
    NSError *error = nil;
    if (![NSFileManager.defaultManager createDirectoryAtURL:self.requestDirectory
        withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions: @0700} error:&error]) {
        [self fail:error];
        return;
    }
    [self prepare:providers index:0 files:[NSMutableArray array]];
}

- (void)prepare:(NSArray<NSItemProvider *> *)providers index:(NSUInteger)index
          files:(NSMutableArray<NSDictionary *> *)files
{
    if (self.cancelled) { [self cleanUp]; return; }
    if (index == providers.count) {
        [self launchAndCommit:files];
        return;
    }
    self.statusLabel.stringValue = [NSString stringWithFormat:
        Text(@"Preparing file %lu of %lu…", @"正在准备第 %lu / %lu 个文件…"),
        (unsigned long)index + 1, (unsigned long)providers.count];
    [providers[index] loadItemForTypeIdentifier:UTTypeFileURL.identifier options:nil
        completionHandler:^(id<NSSecureCoding> item, NSError *loadError) {
            // Copy while the item provider's temporary file/grant is still alive.
            NSError *error = loadError;
            NSURL *url = [(NSObject *)item isKindOfClass:NSURL.class] ? (NSURL *)item : nil;
            if ([(NSObject *)item isKindOfClass:NSData.class]) {
                NSString *value = [[NSString alloc] initWithData:(NSData *)item encoding:NSUTF8StringEncoding];
                if (value != nil) url = [NSURL URLWithString:value];
            }
            NSDictionary *entry = nil;
            if (error == nil && url.isFileURL) {
                BOOL scoped = [url startAccessingSecurityScopedResource];
                NSNumber *regular = nil;
                NSNumber *symlink = nil;
                [url getResourceValue:&regular forKey:NSURLIsRegularFileKey error:&error];
                [url getResourceValue:&symlink forKey:NSURLIsSymbolicLinkKey error:&error];
                if (error == nil && regular.boolValue && !symlink.boolValue) {
                    NSString *name = url.lastPathComponent;
                    NSString *relative = [NSString stringWithFormat:@"%lu/%@", (unsigned long)index, name];
                    NSURL *destination = [self.requestDirectory URLByAppendingPathComponent:relative];
                    if ([NSFileManager.defaultManager createDirectoryAtURL:destination.URLByDeletingLastPathComponent
                        withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions: @0700} error:&error] &&
                        [NSFileManager.defaultManager copyItemAtURL:url toURL:destination error:&error]) {
                        NSDictionary *attributes = [NSFileManager.defaultManager attributesOfItemAtPath:destination.path error:&error];
                        if (attributes != nil) entry = @{@"path": relative, @"size": attributes[NSFileSize]};
                    }
                } else if (error == nil) {
                    error = ShareError(Text(@"Folders and symbolic links are not supported. Share ordinary files instead.",
                        @"暂不支持文件夹和符号链接，请选择普通文件。"));
                }
                if (scoped) [url stopAccessingSecurityScopedResource];
            }
            if (entry == nil && error == nil) error = ShareError(Text(@"Could not read the selected file.", @"无法读取所选文件。"));
            dispatch_async(dispatch_get_main_queue(), ^{
                if (self.cancelled) { [self cleanUp]; return; }
                if (error != nil) { [self fail:error]; return; }
                [files addObject:entry];
                [self prepare:providers index:index + 1 files:files];
            });
        }];
}

- (void)launchAndCommit:(NSArray<NSDictionary *> *)files
{
    if ([NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.castle.sefirah"].count > 0) {
        // Opening an already-running app can deliver a reopen event even with
        // activates=NO. Publish directly and leave its main window alone.
        [self commit:files];
        return;
    }
    NSURL *app = NSBundle.mainBundle.bundleURL.URLByDeletingLastPathComponent
        .URLByDeletingLastPathComponent.URLByDeletingLastPathComponent;
    NSWorkspaceOpenConfiguration *configuration = NSWorkspaceOpenConfiguration.configuration;
    configuration.activates = NO;
    // A sandboxed LaunchServices caller cannot reliably pass arguments/env.
    // The app consumes this fresh one-shot marker before constructing any UI.
    NSError *markerError = nil;
    if (![[NSData data] writeToURL:self.launchMarkerURL options:NSDataWritingAtomic error:&markerError]) {
        [self fail:markerError];
        return;
    }
    // A failed launch leaves no ready manifest, so a later app start cannot send
    // files whose Share operation reported failure/cancellation.
    self.cancelButton.enabled = NO;
    [NSWorkspace.sharedWorkspace openApplicationAtURL:app configuration:configuration
        completionHandler:^(NSRunningApplication *application, NSError *launchError) {
            (void)application;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (launchError != nil) { [self fail:launchError]; return; }
                [self commit:files];
            });
        }];
}

- (void)commit:(NSArray<NSDictionary *> *)files
{
    self.cancelButton.enabled = NO;
    NSError *error = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:
        @{@"version": @1, @"files": files} options:0 error:&error];
    if (data == nil || ![data writeToURL:self.manifestURL options:NSDataWritingAtomic error:&error]) {
        [self fail:error];
        return;
    }
    self.committed = YES;
    [self.extensionContext completeRequestReturningItems:@[] completionHandler:nil];
}

- (void)fail:(NSError *)error
{
    [self cleanUp];
    self.statusLabel.stringValue = error.localizedDescription;
    self.cancelButton.enabled = YES;
    self.cancelButton.title = Text(@"Close", @"关闭");
}

- (void)cleanUp
{
    if (!self.committed && self.requestDirectory != nil) {
        [NSFileManager.defaultManager removeItemAtURL:self.requestDirectory error:nil];
        [NSFileManager.defaultManager removeItemAtURL:self.launchMarkerURL error:nil];
    }
}

- (void)cancel:(id)sender
{
    (void)sender;
    self.cancelled = YES;
    // A provider callback may still be copying. It removes the directory once
    // the copy finishes; do not race recursive deletion against that write.
    [self.extensionContext cancelRequestWithError:
        [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:nil]];
}
@end
