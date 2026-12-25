#import <UIKit/UIKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/message.h>

@interface ShareViewController : UIViewController
@property (nonatomic, assign) BOOL didProcess;
@end

@implementation ShareViewController

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.didProcess) return;
    self.didProcess = YES;
    [self processSharedItems];
}

- (void)processSharedItems {
    NSArray<NSExtensionItem *> *items = self.extensionContext.inputItems;
    if (items.count == 0) {
        [self finishExtension];
        return;
    }

    dispatch_group_t group = dispatch_group_create();
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    NSLock *lock = [[NSLock alloc] init];

    NSString *urlType = UTTypeURL.identifier;
    NSString *textType = UTTypePlainText.identifier;

    for (NSExtensionItem *item in items) {
        NSString *content = [item.attributedContentText.string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (content.length > 0) {
            [lock lock];
            [parts addObject:content];
            [lock unlock];
        }

        for (NSItemProvider *provider in item.attachments) {
            if ([provider hasItemConformingToTypeIdentifier:urlType]) {
                dispatch_group_enter(group);
                [provider loadItemForTypeIdentifier:urlType options:nil completionHandler:^(id<NSSecureCoding> data, NSError *error) {
                    NSString *str = nil;
                    if ([(NSObject *)data isKindOfClass:[NSURL class]]) {
                        str = [(NSURL *)data absoluteString];
                    } else if ([(NSObject *)data isKindOfClass:[NSString class]]) {
                        str = (NSString *)data;
                    }
                    if (str.length > 0) {
                        [lock lock];
                        [parts addObject:str];
                        [lock unlock];
                    }
                    dispatch_group_leave(group);
                }];
            } else if ([provider hasItemConformingToTypeIdentifier:textType]) {
                dispatch_group_enter(group);
                [provider loadItemForTypeIdentifier:textType options:nil completionHandler:^(id<NSSecureCoding> data, NSError *error) {
                    if ([(NSObject *)data isKindOfClass:[NSString class]]) {
                        NSString *s = (NSString *)data;
                        if (s.length > 0) {
                            [lock lock];
                            [parts addObject:s];
                            [lock unlock];
                        }
                    }
                    dispatch_group_leave(group);
                }];
            }
        }
    }

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        NSMutableOrderedSet<NSString *> *unique = [NSMutableOrderedSet orderedSet];
        for (NSString *p in parts) {
            NSString *t = [p stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (t.length > 0) [unique addObject:t];
        }
        NSString *combined = [[unique array] componentsJoinedByString:@"\n"];
        if (combined.length > 0) {
            [self openHostAppWithPayload:combined];
        } else {
            [self finishExtension];
        }
    });
}

- (void)openHostAppWithPayload:(NSString *)payload {
    NSURLComponents *comps = [[NSURLComponents alloc] init];
    comps.scheme = @"seafnavi";
    comps.host = @"share";
    comps.queryItems = @[
        [NSURLQueryItem queryItemWithName:@"payload" value:payload],
        [NSURLQueryItem queryItemWithName:@"autostart" value:@"1"]
    ];
    NSURL *targetURL = comps.URL;
    if (!targetURL) {
        [self finishExtension];
        return;
    }

    UIResponder *responder = self;
    SEL openModSel = NSSelectorFromString(@"openURL:options:completionHandler:");
    SEL openLegacySel = NSSelectorFromString(@"openURL:");

    while (responder != nil) {
        if ([responder isKindOfClass:[UIApplication class]]) {
            if ([responder respondsToSelector:openModSel]) {
                void (*sendOpen)(id, SEL, NSURL *, NSDictionary *, void (^)(BOOL)) = (void *)objc_msgSend;
                sendOpen(responder, openModSel, targetURL, @{}, ^(BOOL success) {
                    [self finishExtension];
                });
                return;
            }
        }
        if ([responder respondsToSelector:openLegacySel]) {
            BOOL (*sendLegacy)(id, SEL, NSURL *) = (void *)objc_msgSend;
            sendLegacy(responder, openLegacySel, targetURL);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.18 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [self finishExtension];
            });
            return;
        }
        responder = [responder nextResponder];
    }
    [self finishExtension];
}

- (void)finishExtension {
    [self.extensionContext completeRequestReturningItems:nil completionHandler:nil];
}

@end
