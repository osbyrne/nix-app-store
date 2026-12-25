/* Minimal macOS bridge for headless nix-app-store-core (Blood FFI).
 *
 * Provides:
 * 1. Actionable macOS notifications for headless `--check` background mode via UNUserNotificationCenter.
 * 2. Resolving the enclosing `.app` bundle path (NSBundle.mainBundle.bundlePath).
 * 3. Invoking the bundled `libmac_app_updater.dylib` (`mac_app_updater_v1`) for Ed25519 self-updates.
 */
#import <Foundation/Foundation.h>
#import <UserNotifications/UserNotifications.h>
#include <dlfcn.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

#define NAS_NOTIF_CATEGORY @"NIX_APP_STORE_UPDATES_AVAILABLE"
#define NAS_NOTIF_ACTION_UPDATE_ALL @"UPDATE_ALL_ACTION"

static BOOL nas_has_bundle_id(void) {
    NSString *bid = NSBundle.mainBundle.bundleIdentifier;
    return bid != nil && bid.length > 0;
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

    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    @try {
        UNUserNotificationCenter *center = [UNUserNotificationCenter currentNotificationCenter];
        UNNotificationAction *updateAll = [UNNotificationAction
            actionWithIdentifier:NAS_NOTIF_ACTION_UPDATE_ALL
                           title:@"Update All"
                         options:UNNotificationActionOptionForeground];
        UNNotificationCategory *category = [UNNotificationCategory
            categoryWithIdentifier:NAS_NOTIF_CATEGORY
                           actions:@[updateAll]
                 intentIdentifiers:@[]
                           options:0];
        [center setNotificationCategories:[NSSet setWithObject:category]];

        UNMutableNotificationContent *content = [[UNMutableNotificationContent alloc] init];
        content.title = title;
        content.body = body;
        content.sound = [UNNotificationSound defaultSound];
        if (actionable != 0) {
            content.categoryIdentifier = NAS_NOTIF_CATEGORY;
        }
        NSString *reqId = (actionable != 0)
            ? @"dev.osbyrne.nix-app-store.updates-available"
            : [NSString stringWithFormat:@"dev.osbyrne.nix-app-store.%@", [NSUUID UUID].UUIDString];
        UNNotificationRequest *req = [UNNotificationRequest requestWithIdentifier:reqId content:content trigger:nil];
        [center addNotificationRequest:req withCompletionHandler:^(__unused NSError *error) {
            dispatch_semaphore_signal(sem);
        }];
        dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)));
    } @catch (__unused NSException *ex) {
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
