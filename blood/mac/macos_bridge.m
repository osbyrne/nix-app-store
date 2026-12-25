/* Native macOS bridge for Nix App Store (Blood FFI).
 *
 * Provides three capabilities not exposed by Blood's pkg/ui:
 * 1. LaunchServices `nix-app-store://` URL delivery via NSAppleEventManager (kAEGetURL).
 * 2. Actionable macOS notifications with an inline "Update All" button via UNUserNotificationCenter.
 * 3. Bundled `libmac_app_updater.dylib` invocation (mac_app_updater_v1) for GitHub DMG & Nix self-updates.
 */
#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#import <UserNotifications/UserNotifications.h>
#include <dlfcn.h>
#include <os/lock.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

#define NAS_QUEUE_CAP 64
#define NAS_NOTIF_CATEGORY @"NIX_UPDATES_AVAILABLE"
#define NAS_NOTIF_ACTION_UPDATE_ALL @"UPDATE_ALL_ACTION"

/* Notification action codes polled by Blood:
 * 0 = none
 * 1 = notification clicked (open Updates tab)
 * 2 = "Update All" action clicked (open Updates and run Update All)
 */
#define NAS_NOTIF_EVENT_NONE 0
#define NAS_NOTIF_EVENT_OPEN_UPDATES 1
#define NAS_NOTIF_EVENT_UPDATE_ALL 2

static os_unfair_lock g_lock = OS_UNFAIR_LOCK_INIT;
static NSMutableArray<NSString *> *g_url_queue = nil;
static int32_t g_notif_queue[NAS_QUEUE_CAP];
static uint32_t g_notif_head = 0;
static uint32_t g_notif_count = 0;

static void nas_push_url(NSString *url_str) {
    if (url_str == nil || url_str.length == 0) return;
    os_unfair_lock_lock(&g_lock);
    if (g_url_queue == nil) {
        g_url_queue = [NSMutableArray arrayWithCapacity:8];
    }
    if (g_url_queue.count >= NAS_QUEUE_CAP) {
        [g_url_queue removeObjectAtIndex:0];
    }
    [g_url_queue addObject:[url_str copy]];
    os_unfair_lock_unlock(&g_lock);
}

static void nas_push_notif_event(int32_t ev) {
    os_unfair_lock_lock(&g_lock);
    if (g_notif_count >= NAS_QUEUE_CAP) {
        g_notif_head = (g_notif_head + 1u) % NAS_QUEUE_CAP;
        g_notif_count--;
    }
    uint32_t tail = (g_notif_head + g_notif_count) % NAS_QUEUE_CAP;
    g_notif_queue[tail] = ev;
    g_notif_count++;
    os_unfair_lock_unlock(&g_lock);
}

static BOOL nas_has_bundle_id(void) {
    NSString *bid = NSBundle.mainBundle.bundleIdentifier;
    return bid != nil && bid.length > 0;
}

@interface NASUrlEventHandler : NSObject
- (void)handleGetURLEvent:(NSAppleEventDescriptor *)event
           withReplyEvent:(NSAppleEventDescriptor *)replyEvent;
@end

@implementation NASUrlEventHandler
- (void)handleGetURLEvent:(NSAppleEventDescriptor *)event
           withReplyEvent:(__unused NSAppleEventDescriptor *)replyEvent {
    NSAppleEventDescriptor *direct = [event paramDescriptorForKeyword:keyDirectObject];
    NSString *urlString = direct.stringValue;
    if (urlString != nil && urlString.length > 0) {
        nas_push_url(urlString);
        if (NSApp != nil) {
            [NSApp activateIgnoringOtherApps:YES];
        }
    }
}
@end

@interface NASNotificationDelegate : NSObject <UNUserNotificationCenterDelegate>
@end

@implementation NASNotificationDelegate
- (void)userNotificationCenter:(__unused UNUserNotificationCenter *)center
       willPresentNotification:(__unused UNNotification *)notification
         withCompletionHandler:(void (^)(UNNotificationPresentationOptions))completionHandler {
    completionHandler(UNNotificationPresentationOptionBanner | UNNotificationPresentationOptionSound);
}

- (void)userNotificationCenter:(__unused UNUserNotificationCenter *)center
didReceiveNotificationResponse:(UNNotificationResponse *)response
         withCompletionHandler:(void (^)(void))completionHandler {
    if ([response.actionIdentifier isEqualToString:NAS_NOTIF_ACTION_UPDATE_ALL]) {
        nas_push_notif_event(NAS_NOTIF_EVENT_UPDATE_ALL);
    } else {
        nas_push_notif_event(NAS_NOTIF_EVENT_OPEN_UPDATES);
    }
    if (NSApp != nil) {
        [NSApp activateIgnoringOtherApps:YES];
    }
    completionHandler();
}
@end

static NASUrlEventHandler *g_url_handler = nil;
static NASNotificationDelegate *g_notif_delegate = nil;
static BOOL g_initialized = NO;

static void nas_configure_notifications_on_main(void) {
    if (!nas_has_bundle_id()) return;
    @try {
        UNUserNotificationCenter *center = [UNUserNotificationCenter currentNotificationCenter];
        if (g_notif_delegate == nil) {
            g_notif_delegate = [[NASNotificationDelegate alloc] init];
        }
        center.delegate = g_notif_delegate;

        UNNotificationAction *updateAll = [UNNotificationAction
            actionWithIdentifier:NAS_NOTIF_ACTION_UPDATE_ALL
                           title:@"Update All"
                         options:UNNotificationActionOptionForeground];
        UNNotificationCategory *category = [UNNotificationCategory
            categoryWithIdentifier:NAS_NOTIF_CATEGORY
                           actions:@[updateAll]
                 intentIdentifiers:@[]
                           options:UNNotificationCategoryOptionCustomDismissAction];
        [center setNotificationCategories:[NSSet setWithObject:category]];
    } @catch (__unused NSException *ex) {
    }
}

int32_t nas_mac_init(void) {
    void (^setup)(void) = ^{
        if (g_initialized) return;
        g_initialized = YES;

        if (g_url_handler == nil) {
            g_url_handler = [[NASUrlEventHandler alloc] init];
        }
        [[NSAppleEventManager sharedAppleEventManager]
            setEventHandler:g_url_handler
                andSelector:@selector(handleGetURLEvent:withReplyEvent:)
              forEventClass:kInternetEventClass
                 andEventID:kAEGetURL];

        nas_configure_notifications_on_main();
        if (nas_has_bundle_id()) {
            @try {
                [[UNUserNotificationCenter currentNotificationCenter]
                    requestAuthorizationWithOptions:(UNAuthorizationOptionAlert | UNAuthorizationOptionSound | UNAuthorizationOptionBadge)
                                  completionHandler:^(__unused BOOL granted, __unused NSError *error) {}];
            } @catch (__unused NSException *ex) {
            }
        }
    };

    if ([NSThread isMainThread]) {
        setup();
    } else {
        dispatch_sync(dispatch_get_main_queue(), setup);
    }
    return 0;
}

int64_t nas_mac_poll_url(uint8_t *out_ptr, uint64_t out_cap) {
    if (out_ptr == NULL || out_cap == 0) return 0;
    NSString *next = nil;
    os_unfair_lock_lock(&g_lock);
    if (g_url_queue != nil && g_url_queue.count > 0) {
        next = g_url_queue[0];
        [g_url_queue removeObjectAtIndex:0];
    }
    os_unfair_lock_unlock(&g_lock);
    if (next == nil) return 0;

    NSData *utf8 = [next dataUsingEncoding:NSUTF8StringEncoding];
    if (utf8 == nil || utf8.length == 0) return 0;
    uint64_t n = (uint64_t)utf8.length;
    if (n > out_cap) n = out_cap;
    memcpy(out_ptr, utf8.bytes, (size_t)n);
    return (int64_t)n;
}

int32_t nas_mac_poll_notif_action(void) {
    int32_t ev = NAS_NOTIF_EVENT_NONE;
    os_unfair_lock_lock(&g_lock);
    if (g_notif_count > 0) {
        ev = g_notif_queue[g_notif_head];
        g_notif_head = (g_notif_head + 1u) % NAS_QUEUE_CAP;
        g_notif_count--;
    }
    os_unfair_lock_unlock(&g_lock);
    return ev;
}

int32_t nas_mac_notify(
    const uint8_t *title_ptr, uint64_t title_len,
    const uint8_t *body_ptr, uint64_t body_len,
    int32_t actionable
) {
    if (!nas_has_bundle_id()) return -1;
    NSString *title = (title_ptr != NULL && title_len > 0)
        ? [[NSString alloc] initWithBytes:title_ptr length:(NSUInteger)title_len encoding:NSUTF8StringEncoding]
        : @"Nix App Store";
    NSString *body = (body_ptr != NULL && body_len > 0)
        ? [[NSString alloc] initWithBytes:body_ptr length:(NSUInteger)body_len encoding:NSUTF8StringEncoding]
        : @"";
    if (title == nil) title = @"Nix App Store";
    if (body == nil) body = @"";

    void (^post)(void) = ^{
        nas_configure_notifications_on_main();
        @try {
            UNUserNotificationCenter *center = [UNUserNotificationCenter currentNotificationCenter];
            UNMutableNotificationContent *content = [[UNMutableNotificationContent alloc] init];
            content.title = title;
            content.body = body;
            content.sound = [UNNotificationSound defaultSound];
            if (actionable != 0) {
                content.categoryIdentifier = NAS_NOTIF_CATEGORY;
            }
            NSString *reqId = (actionable != 0)
                ? @"nix-app-store-updates"
                : [NSString stringWithFormat:@"nix-app-store-%@", [NSUUID UUID].UUIDString];
            UNNotificationRequest *req = [UNNotificationRequest requestWithIdentifier:reqId content:content trigger:nil];
            [center addNotificationRequest:req withCompletionHandler:^(__unused NSError *error) {}];
        } @catch (__unused NSException *ex) {
        }
    };

    if ([NSThread isMainThread]) {
        post();
    } else {
        dispatch_async(dispatch_get_main_queue(), post);
    }
    return 0;
}

int64_t nas_mac_bundle_path(uint8_t *out_ptr, uint64_t out_cap) {
    if (out_ptr == NULL || out_cap == 0) return 0;
    NSString *path = NSBundle.mainBundle.bundlePath;
    if (path == nil || ![path hasSuffix:@".app"]) return 0;
    NSData *utf8 = [path dataUsingEncoding:NSUTF8StringEncoding];
    if (utf8 == nil || utf8.length == 0) return 0;
    uint64_t n = (uint64_t)utf8.length;
    if (n > out_cap) n = out_cap;
    memcpy(out_ptr, utf8.bytes, (size_t)n);
    return (int64_t)n;
}

static int64_t nas_write_json_error(const char *msg, uint8_t *out_ptr, uint64_t out_cap) {
    NSString *nsMsg = [NSString stringWithUTF8String:(msg != NULL ? msg : "Updater error")];
    NSDictionary *dict = @{ @"error": nsMsg ?: @"Updater error" };
    NSData *data = [NSJSONSerialization dataWithJSONObject:dict options:0 error:nil];
    if (data == nil || data.length == 0) return -1;
    uint64_t n = (uint64_t)data.length;
    if (n > out_cap) n = out_cap;
    memcpy(out_ptr, data.bytes, (size_t)n);
    return (int64_t)n;
}

typedef intptr_t (*mac_app_updater_v1_fn)(
    const uint8_t *in_ptr, size_t in_len,
    uint8_t *out_ptr, size_t out_cap
);

int64_t nas_mac_updater_call(
    const uint8_t *req_ptr, uint64_t req_len,
    uint8_t *out_ptr, uint64_t out_cap
) {
    if (req_ptr == NULL || req_len == 0 || out_ptr == NULL || out_cap == 0) {
        return nas_write_json_error("Invalid updater request.", out_ptr, out_cap);
    }

    NSURL *fwURL = NSBundle.mainBundle.privateFrameworksURL;
    if (fwURL == nil) {
        return nas_write_json_error("This build cannot load the app updater.", out_ptr, out_cap);
    }
    NSString *dylibPath = [fwURL URLByAppendingPathComponent:@"libmac_app_updater.dylib"].path;
    if (dylibPath == nil || dylibPath.length == 0) {
        return nas_write_json_error("This build cannot load the app updater.", out_ptr, out_cap);
    }

    // Only load the library sealed inside this app bundle (never search DYLD paths).
    void *lib = dlopen(dylibPath.fileSystemRepresentation, RTLD_NOW | RTLD_LOCAL);
    if (lib == NULL) {
        return nas_write_json_error("This build cannot load the app updater.", out_ptr, out_cap);
    }

    mac_app_updater_v1_fn invoke = (mac_app_updater_v1_fn)dlsym(lib, "mac_app_updater_v1");
    if (invoke == NULL) {
        dlclose(lib);
        return nas_write_json_error("Incompatible app updater version.", out_ptr, out_cap);
    }

    intptr_t written = invoke(req_ptr, (size_t)req_len, out_ptr, (size_t)out_cap);
    dlclose(lib);
    if (written <= 0 || (uint64_t)written > out_cap) {
        return nas_write_json_error("Invalid updater reply.", out_ptr, out_cap);
    }
    return (int64_t)written;
}
