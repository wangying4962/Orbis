#import <AppKit/AppKit.h>
#include <QApplication>
#include <QMenu>
#include <QSystemTrayIcon>
#include <cstdio>

// macOS 27 can start tracking the menu after the original click has gone.
// Supply the event only to this process. No desktop input or open menu is needed.
@interface TrayTestApplication : NSApplication
@property(nonatomic, strong) NSEvent *testEvent;
@end

@implementation TrayTestApplication
- (NSEvent *)currentEvent {
    return self.testEvent ?: [super currentEvent];
}
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        auto *native = (TrayTestApplication *)[TrayTestApplication sharedApplication];
        [native setActivationPolicy:NSApplicationActivationPolicyProhibited];
        QApplication app(argc, argv);
        if (app.platformName() != "cocoa") {
            std::fprintf(stderr, "This test requires the Cocoa platform plugin.\n");
            return 1;
        }

        QMenu menu;
        menu.addAction("Open");
        QPixmap image(16, 16);
        image.fill(Qt::black);
        QSystemTrayIcon tray{QIcon(image)};
        tray.setContextMenu(&menu);
        int count = 0;
        auto reason = QSystemTrayIcon::Unknown;
        QObject::connect(&tray, &QSystemTrayIcon::activated, [&](auto value) {
            ++count;
            reason = value;
        });
        tray.show();
        NSMenu *nativeMenu = menu.toNSMenu();
        if (!nativeMenu) return 1;

        auto check = [&](NSEvent *event, QSystemTrayIcon::ActivationReason expected) {
            count = 0;
            native.testEvent = event;
            @try {
                [NSNotificationCenter.defaultCenter postNotificationName:NSMenuDidBeginTrackingNotification
                                                                   object:nativeMenu];
            } @catch (NSException *exception) {
                std::fprintf(stderr, "Event %ld threw %s\n", long(event.type), exception.name.UTF8String);
                return false;
            } @finally {
                native.testEvent = nil;
            }
            std::printf("Event %ld: count=%d reason=%d expected=%d\n", long(event.type),
                        count, int(reason), int(expected));
            return count == 1 && reason == expected;
        };
        bool ok = check([NSEvent mouseEventWithType:NSEventTypeLeftMouseDown
            location:NSZeroPoint modifierFlags:0 timestamp:1 windowNumber:0 context:nil
            eventNumber:1 clickCount:1 pressure:1], QSystemTrayIcon::Trigger);
        ok &= check([NSEvent enterExitEventWithType:NSEventTypeMouseExited
            location:NSZeroPoint modifierFlags:0 timestamp:2 windowNumber:0 context:nil
            eventNumber:2 trackingNumber:1 userData:nullptr], QSystemTrayIcon::Unknown);
        ok &= check([NSEvent otherEventWithType:NSEventTypeSystemDefined
            location:NSZeroPoint modifierFlags:0 timestamp:3 windowNumber:0 context:nil
            subtype:7 data1:1 data2:1], QSystemTrayIcon::Unknown);
        tray.hide();
        return ok ? 0 : 1;
    }
}
