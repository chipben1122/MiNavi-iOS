// MiNavi - Native ARM64 iOS Navigation App for iPhone + Xiaomi Smart Band 9 (Mi Band 9)
// Supports:
// 1. Turn-by-turn directions synced to Mi Band 9 via Bluetooth ANCS (works when screen is locked!)
// 2. Receiving "Chia se chi duong" / "Chia se dia diem" directly from Google Maps Share Sheet
// 3. Motorbike mode avoiding car-only expressways (Cao toc / CT) in Vietnam
// 4. Vietnamese voice guidance (vi-VN), Saved 1-tap places, Paste Zalo/Maps link, Sofa Simulator

#import <UIKit/UIKit.h>
#import <MapKit/MapKit.h>
#import <CoreLocation/CoreLocation.h>
#import <UserNotifications/UserNotifications.h>
#import <AVFoundation/AVFoundation.h>

typedef NS_ENUM(NSInteger, MNTransportMode) {
    MNTransportMotorbike = 0,
    MNTransportCar = 1,
    MNTransportWalking = 2
};

// ============================================================================
// Models & Helpers
// ============================================================================
@interface MNNavStep : NSObject
@property (nonatomic, copy) NSString *instruction;
@property (nonatomic, copy) NSString *streetName;
@property (nonatomic, copy) NSString *bandEmoji;
@property (nonatomic, copy) NSString *sfSymbol;
@property (nonatomic, copy) NSString *shortAction;
@property (nonatomic, assign) CLLocationDistance distance;
@property (nonatomic, assign) CLLocationCoordinate2D targetCoord;
@property (nonatomic, assign) BOOL isArrival;
@end

@implementation MNNavStep
@end

static NSString *MNFormatDistance(CLLocationDistance meters) {
    if (meters < 15.0) return @"Ngay đây";
    if (meters < 1000.0) {
        NSInteger r = (NSInteger)(round(meters / 10.0) * 10.0);
        if (r < 10) r = 10;
        return [NSString stringWithFormat:@"%ldm", (long)r];
    }
    double km = meters / 1000.0;
    if (km < 10.0) return [NSString stringWithFormat:@"%.1f km", km];
    return [NSString stringWithFormat:@"%.0f km", km];
}

static NSString *MNFormatETA(NSTimeInterval seconds) {
    NSInteger mins = MAX(1, (NSInteger)round(seconds / 60.0));
    if (mins < 60) return [NSString stringWithFormat:@"%ld phút", (long)mins];
    NSInteger h = mins / 60;
    NSInteger m = mins % 60;
    return m > 0 ? [NSString stringWithFormat:@"%ldg %ldp", (long)h, (long)m]
                 : [NSString stringWithFormat:@"%ld giờ", (long)h];
}

static void MNParseManeuver(NSString *instruction, BOOL isLast, NSString **outEmoji, NSString **outSymbol, NSString **outAction, BOOL *outArrive) {
    NSString *s = instruction.lowercaseString ?: @"";
    *outArrive = NO;
    if (isLast && ([s containsString:@"đích"] || [s containsString:@"đến"] || [s containsString:@"destination"] || [s containsString:@"arrive"])) {
        *outEmoji = @"🏁"; *outSymbol = @"flag.checkered"; *outAction = @"Đến nơi"; *outArrive = YES;
        return;
    }
    if ([s containsString:@"quay đầu"] || [s containsString:@"u-turn"] || [s containsString:@"uturn"]) {
        *outEmoji = @"↩️"; *outSymbol = @"arrow.uturn.down"; *outAction = @"Quay đầu"; return;
    }
    if ([s containsString:@"vòng xuyến"] || [s containsString:@"bùng binh"] || [s containsString:@"roundabout"]) {
        *outEmoji = @"🔄"; *outSymbol = @"arrow.triangle.2.circlepath"; *outAction = @"Vào vòng xuyến"; return;
    }
    if ([s containsString:@"ngoặt gấp sang trái"] || [s containsString:@"sharp left"]) {
        *outEmoji = @"↙️"; *outSymbol = @"arrow.down.left"; *outAction = @"Ngoặt trái"; return;
    }
    if ([s containsString:@"ngoặt gấp sang phải"] || [s containsString:@"sharp right"]) {
        *outEmoji = @"↘️"; *outSymbol = @"arrow.down.right"; *outAction = @"Ngoặt phải"; return;
    }
    if ([s containsString:@"chếch sang trái"] || [s containsString:@"nhẹ sang trái"] || [s containsString:@"slight left"] || [s containsString:@"keep left"] || [s containsString:@"phía bên trái"]) {
        *outEmoji = @"↖️"; *outSymbol = @"arrow.up.left"; *outAction = @"Chếch trái"; return;
    }
    if ([s containsString:@"chếch sang phải"] || [s containsString:@"nhẹ sang phải"] || [s containsString:@"slight right"] || [s containsString:@"keep right"] || [s containsString:@"phía bên phải"]) {
        *outEmoji = @"↗️"; *outSymbol = @"arrow.up.right"; *outAction = @"Chếch phải"; return;
    }
    if ([s containsString:@"rẽ trái"] || [s containsString:@"sang trái"] || [s containsString:@"turn left"]) {
        *outEmoji = @"⬅️"; *outSymbol = @"arrow.turn.up.left"; *outAction = @"Rẽ trái"; return;
    }
    if ([s containsString:@"rẽ phải"] || [s containsString:@"sang phải"] || [s containsString:@"turn right"]) {
        *outEmoji = @"➡️"; *outSymbol = @"arrow.turn.up.right"; *outAction = @"Rẽ phải"; return;
    }
    *outEmoji = @"⬆️"; *outSymbol = @"arrow.up"; *outAction = @"Đi thẳng";
}

static NSString *MNExtractStreet(NSString *instruction) {
    NSArray<NSString *> *seps = @[@" vào ", @" sang ", @" trên ", @" hướng về ", @" onto ", @" toward ", @" on "];
    for (NSString *sep in seps) {
        NSRange r = [instruction rangeOfString:sep options:NSCaseInsensitiveSearch];
        if (r.location != NSNotFound) {
            NSString *tail = [[instruction substringFromIndex:NSMaxRange(r)] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (tail.length > 0) return tail;
        }
    }
    return instruction.length > 0 ? instruction : @"Tiếp tục đi thẳng";
}

static NSString *MNShortenStreetForWrist(NSString *street) {
    if (street.length == 0) return @"";
    if ([street hasPrefix:@"Đường "]) {
        return [NSString stringWithFormat:@"Đ. %@", [street substringFromIndex:6]];
    }
    if ([street hasPrefix:@"đường "]) {
        return [NSString stringWithFormat:@"Đ. %@", [street substringFromIndex:6]];
    }
    return street;
}

static NSString *MNGiant3LineArrow(NSString *bandEmoji) {
    if ([bandEmoji isEqualToString:@"⬅️"]) {
        return @"　 ／\n◀━━━━\n　 ＼";
    }
    if ([bandEmoji isEqualToString:@"➡️"]) {
        return @"　　 ＼\n━━━━▶\n　　 ／";
    }
    if ([bandEmoji isEqualToString:@"↖️"] || [bandEmoji isEqualToString:@"↙️"]) {
        return @"◀━━┓\n　　┃";
    }
    if ([bandEmoji isEqualToString:@"↗️"] || [bandEmoji isEqualToString:@"↘️"]) {
        return @"┏━━▶\n┃";
    }
    if ([bandEmoji isEqualToString:@"↩️"]) {
        return @"┏━━┓\n▼　┃\n　　┃";
    }
    if ([bandEmoji isEqualToString:@"🔄"]) {
        return @"┏━━▶\n◀━━┛";
    }
    if ([bandEmoji isEqualToString:@"🏁"]) {
        return @"🏁  🏁  🏁";
    }
    return @"　 ▲\n　 ┃\n　 ┃";
}

// ============================================================================
// Mi Band 9 / Huawei Band 11 ANCS Notification Manager & Vietnamese Voice
// ============================================================================
// Arrow display styles:
// 0 = Khổng lồ 3 dòng (Giant 3-Line GB2312 vector arrow — default!)
// 1 = Cụm 3 mũi tên lớn (Triple bold emoji ⬅️⬅️⬅️ + ▶▶▶)
// 2 = Tiêu chuẩn gọn (1 mũi tên)
@interface MNNotificationManager : NSObject <UNUserNotificationCenterDelegate, AVSpeechSynthesizerDelegate>
@property (nonatomic, assign) NSInteger slotToggle;
@property (nonatomic, copy) NSString *lastSig;
@property (nonatomic, strong) NSDate *lastSentDate;
@property (nonatomic, strong) AVSpeechSynthesizer *synth;
@property (nonatomic, assign) BOOL voiceMuted;
+ (instancetype)shared;
- (void)requestPermission;
- (void)pushStep:(MNNavStep *)step distance:(CLLocationDistance)dist summary:(NSString *)summary urgent:(BOOL)urgent force:(BOOL)force;
- (void)pushRawTitle:(NSString *)title body:(NSString *)body delay:(NSTimeInterval)delay;
- (void)clearAlerts;
- (void)speak:(NSString *)text;
- (void)stopSpeaking;
@end

@implementation MNNotificationManager

+ (instancetype)shared {
    static MNNotificationManager *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ inst = [[MNNotificationManager alloc] init]; });
    return inst;
}

- (instancetype)init {
    if ((self = [super init])) {
        [UNUserNotificationCenter currentNotificationCenter].delegate = self;
        _synth = [[AVSpeechSynthesizer alloc] init];
        _synth.delegate = self;
        _lastSentDate = [NSDate distantPast];
    }
    return self;
}

- (void)requestPermission {
    [[UNUserNotificationCenter currentNotificationCenter]
        requestAuthorizationWithOptions:(UNAuthorizationOptionAlert | UNAuthorizationOptionSound | UNAuthorizationOptionBadge)
                      completionHandler:^(BOOL granted, NSError *error) {}];
}

- (NSInteger)arrowStyle {
    return [[NSUserDefaults standardUserDefaults] integerForKey:@"minavi.arrow_style"];
}

- (void)setArrowStyle:(NSInteger)style {
    [[NSUserDefaults standardUserDefaults] setInteger:style forKey:@"minavi.arrow_style"];
}

- (void)pushStep:(MNNavStep *)step distance:(CLLocationDistance)dist summary:(NSString *)summary urgent:(BOOL)urgent force:(BOOL)force {
    NSString *dText = [MNFormatDistance(dist) uppercaseString];
    NSInteger style = [self arrowStyle];
    NSString *shortStreet = MNShortenStreetForWrist(step.streetName.length > 0 ? step.streetName : step.instruction);

    NSString *title = nil;
    NSMutableString *body = [NSMutableString string];

    if (step.isArrival) {
        title = @"🏁🏁  ĐÃ ĐẾN NƠI!";
        [body appendString:shortStreet];
    } else if (style == 0) {
        // Kiểu 0 (Mặc định): Mũi tên Vector Khổng lồ 3 Dòng + Số mét to rõ trên Tiêu đề
        title = urgent
            ? [NSString stringWithFormat:@"%@%@ %@ • %@", step.bandEmoji, step.bandEmoji, dText, step.shortAction.uppercaseString]
            : [NSString stringWithFormat:@"%@ %@ • %@", step.bandEmoji, dText, step.shortAction];
        [body appendFormat:@"%@\n%@", MNGiant3LineArrow(step.bandEmoji), shortStreet];
        if (!urgent && summary.length > 0) {
            [body appendFormat:@"\n%@", summary];
        }
    } else if (style == 1) {
        // Kiểu 1: Cụm 3 Mũi Tên Màu Đậm (⬅️⬅️⬅️ 40M)
        title = [NSString stringWithFormat:@"%@%@%@  %@", step.bandEmoji, step.bandEmoji, step.bandEmoji, dText];
        [body appendFormat:@"%@\n%@", step.shortAction.uppercaseString, shortStreet];
        if (!urgent && summary.length > 0) {
            [body appendFormat:@"\n%@", summary];
        }
    } else {
        // Kiểu 2: Gọn nhẹ tiêu chuẩn
        if (urgent) {
            title = [NSString stringWithFormat:@"%@ %@ (%@)", step.bandEmoji, step.shortAction.uppercaseString, dText];
        } else {
            title = [NSString stringWithFormat:@"%@ %@ • %@", step.bandEmoji, MNFormatDistance(dist), step.shortAction];
        }
        [body appendString:shortStreet];
        if (summary.length > 0) {
            [body appendFormat:@"\n%@", summary];
        }
    }

    NSString *sig = [NSString stringWithFormat:@"%ld|%@|%@", (long)style, title, shortStreet];
    if (!force && [sig isEqualToString:self.lastSig] && [[NSDate date] timeIntervalSinceDate:self.lastSentDate] < 8.0) {
        return;
    }
    self.lastSig = sig;
    self.lastSentDate = [NSDate date];
    [self pushRawTitle:title body:body delay:0];
}

- (void)pushRawTitle:(NSString *)title body:(NSString *)body delay:(NSTimeInterval)delay {
    NSArray<NSString *> *slots = @[@"minavi.turn.0", @"minavi.turn.1"];
    UNUserNotificationCenter *center = [UNUserNotificationCenter currentNotificationCenter];
    [center removeDeliveredNotificationsWithIdentifiers:slots];

    UNMutableNotificationContent *content = [[UNMutableNotificationContent alloc] init];
    content.title = title;
    content.body = body;
    content.sound = [UNNotificationSound defaultSound];
    if (@available(iOS 15.0, *)) {
        content.interruptionLevel = UNNotificationInterruptionLevelTimeSensitive;
    }

    self.slotToggle = (self.slotToggle + 1) % 2;
    NSString *ident = slots[self.slotToggle];
    UNNotificationTrigger *trigger = (delay > 0.1)
        ? [UNTimeIntervalNotificationTrigger triggerWithTimeInterval:delay repeats:NO]
        : nil;
    UNNotificationRequest *req = [UNNotificationRequest requestWithIdentifier:ident content:content trigger:trigger];
    [center addNotificationRequest:req withCompletionHandler:nil];
}

- (void)clearAlerts {
    NSArray<NSString *> *slots = @[@"minavi.turn.0", @"minavi.turn.1"];
    [[UNUserNotificationCenter currentNotificationCenter] removeDeliveredNotificationsWithIdentifiers:slots];
    [[UNUserNotificationCenter currentNotificationCenter] removePendingNotificationRequestsWithIdentifiers:slots];
    self.lastSig = nil;
}

// CRITICAL: Including UNNotificationPresentationOptionList makes iOS broadcast via Bluetooth ANCS to Mi Band 9 even when foregrounded!
- (void)userNotificationCenter:(UNUserNotificationCenter *)center
       willPresentNotification:(UNNotification *)notification
         withCompletionHandler:(void (^)(UNNotificationPresentationOptions))completionHandler {
    completionHandler(UNNotificationPresentationOptionBanner | UNNotificationPresentationOptionList | UNNotificationPresentationOptionSound);
}

- (void)speak:(NSString *)text {
    if (self.voiceMuted || text.length == 0) return;
    AVAudioSession *sess = [AVAudioSession sharedInstance];
    [sess setCategory:AVAudioSessionCategoryPlayback
                 mode:AVAudioSessionModeVoicePrompt
              options:(AVAudioSessionCategoryOptionDuckOthers | AVAudioSessionCategoryOptionInterruptSpokenAudioAndMixWithOthers)
                error:nil];
    [sess setActive:YES error:nil];
    if (self.synth.isSpeaking) [self.synth stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
    AVSpeechUtterance *utt = [AVSpeechUtterance speechUtteranceWithString:text];
    utt.voice = [AVSpeechSynthesisVoice voiceWithLanguage:@"vi-VN"];
    utt.rate = 0.51f;
    [self.synth speakUtterance:utt];
}

- (void)stopSpeaking {
    if (self.synth.isSpeaking) [self.synth stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
    [[AVAudioSession sharedInstance] setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:nil];
}

- (void)speechSynthesizer:(AVSpeechSynthesizer *)synthesizer didFinishSpeechUtterance:(AVSpeechUtterance *)utterance {
    [[AVAudioSession sharedInstance] setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:nil];
}

@end

// ============================================================================
// Google Maps Shared Route & URL Resolver
// ============================================================================
@interface MNGoogleShareResolver : NSObject
+ (void)resolveText:(NSString *)rawText
         nearCenter:(CLLocationCoordinate2D)center
          hasCenter:(BOOL)hasCenter
         completion:(void (^)(NSString *name, CLLocationCoordinate2D coord, NSNumber *modeHint, NSError *error))completion;
@end

@implementation MNGoogleShareResolver

+ (BOOL)matchLatLng:(NSString *)pattern inText:(NSString *)text latIdx:(NSInteger)latIdx lngIdx:(NSInteger)lngIdx lastMatch:(BOOL)useLast outCoord:(CLLocationCoordinate2D *)outCoord {
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:nil];
    if (!re) return NO;
    NSArray<NSTextCheckingResult *> *matches = [re matchesInString:text options:0 range:NSMakeRange(0, text.length)];
    NSTextCheckingResult *m = useLast ? matches.lastObject : matches.firstObject;
    if (!m || m.numberOfRanges <= MAX(latIdx, lngIdx)) return NO;
    double lat = [[text substringWithRange:[m rangeAtIndex:latIdx]] doubleValue];
    double lng = [[text substringWithRange:[m rangeAtIndex:lngIdx]] doubleValue];
    if (fabs(lat) <= 90.0 && fabs(lng) <= 180.0 && (fabs(lat) > 0.0001 || fabs(lng) > 0.0001)) {
        *outCoord = CLLocationCoordinate2DMake(lat, lng);
        return YES;
    }
    return NO;
}

+ (NSString *)extractTitleFromShareText:(NSString *)text {
    NSArray<NSString *> *pats = @[
        @"(?:Từ|từ)\\s+.+?\\s+đến\\s+(.+?)(?:\\s+qua\\s+|\\.\\s*$|\\n|$)",
        @"(?:From|from)\\s+.+?\\s+to\\s+(.+?)(?:\\s+via\\s+|\\.\\s*$|\\n|$)"
    ];
    for (NSString *p in pats) {
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:p options:0 error:nil];
        NSTextCheckingResult *m = [re firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
        if (m && m.numberOfRanges >= 2) {
            NSString *cand = [[text substringWithRange:[m rangeAtIndex:1]] stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" .,;\n\t"]];
            if (cand.length > 0 && ![cand.lowercaseString hasPrefix:@"http"]) return cand;
        }
    }
    NSArray<NSString *> *lines = [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    NSMutableArray<NSString *> *cleanLines = [NSMutableArray array];
    for (NSString *l in lines) {
        NSString *t = [l stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (t.length > 0) [cleanLines addObject:t];
    }
    if (cleanLines.count >= 2) {
        NSString *first = cleanLines[0];
        NSString *low = first.lowercaseString;
        if (![low hasPrefix:@"http"] && ![low containsString:@"đã chia sẻ tuyến đường"] && ![low containsString:@"shared route"]) {
            return first;
        }
    }
    return nil;
}

+ (NSString *)cleanTitle:(NSString *)raw {
    NSString *s = [[raw stringByReplacingOccurrencesOfString:@"+" withString:@" "] stringByRemovingPercentEncoding] ?: raw;
    s = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSArray<NSString *> *parts = [s componentsSeparatedByString:@","];
    if (parts.count >= 3) {
        return [[NSString stringWithFormat:@"%@,%@", parts[0], parts[1]] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    }
    return s;
}

+ (NSString *)lastDirSegment:(NSString *)urlStr {
    NSRange r = [urlStr rangeOfString:@"/maps/dir/" options:NSCaseInsensitiveSearch];
    if (r.location == NSNotFound) return nil;
    NSString *tail = [urlStr substringFromIndex:NSMaxRange(r)];
    NSRange q = [tail rangeOfString:@"?"];
    if (q.location != NSNotFound) tail = [tail substringToIndex:q.location];
    NSArray<NSString *> *segs = [tail componentsSeparatedByString:@"/"];
    NSMutableArray<NSString *> *wps = [NSMutableArray array];
    for (NSString *seg in segs) {
        NSString *t = [seg stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (t.length == 0) continue;
        if ([t hasPrefix:@"@"] || [t.lowercaseString hasPrefix:@"data="] || [t.lowercaseString isEqualToString:@"am=t"]) break;
        NSString *dec = [[t stringByReplacingOccurrencesOfString:@"+" withString:@" "] stringByRemovingPercentEncoding] ?: t;
        if (dec.length > 0 && ![dec isEqualToString:@"''"]) [wps addObject:dec];
    }
    return wps.lastObject;
}

+ (void)searchPlace:(NSString *)query
         nearCenter:(CLLocationCoordinate2D)center
          hasCenter:(BOOL)hasCenter
         modeNumber:(NSNumber *)modeHint
      overrideTitle:(NSString *)overrideTitle
         completion:(void (^)(NSString *, CLLocationCoordinate2D, NSNumber *, NSError *))completion {
    MKLocalSearchRequest *req = [[MKLocalSearchRequest alloc] init];
    req.naturalLanguageQuery = query;
    if (hasCenter) {
        req.region = MKCoordinateRegionMakeWithDistance(center, 35000, 35000);
    }
    [[[MKLocalSearch alloc] initWithRequest:req] startWithCompletionHandler:^(MKLocalSearchResponse *resp, NSError *err) {
        MKMapItem *first = resp.mapItems.firstObject;
        if (!first) {
            NSError *e = err ?: [NSError errorWithDomain:@"MiNavi" code:404 userInfo:@{NSLocalizedDescriptionKey: @"Không tìm thấy địa điểm này trên bản đồ."}];
            completion(nil, kCLLocationCoordinate2DInvalid, nil, e);
            return;
        }
        NSString *finalName = overrideTitle.length > 0 ? overrideTitle : (first.name ?: query);
        completion(finalName, first.placemark.coordinate, modeHint, nil);
    }];
}

+ (void)resolveExpandedURL:(NSString *)urlStr
             fallbackTitle:(NSString *)fallbackTitle
                nearCenter:(CLLocationCoordinate2D)center
                 hasCenter:(BOOL)hasCenter
                completion:(void (^)(NSString *, CLLocationCoordinate2D, NSNumber *, NSError *))completion {
    NSString *low = urlStr.lowercaseString;
    NSNumber *modeHint = nil;
    if ([low containsString:@"!3e9"] || [low containsString:@"travelmode=two-wheeler"] || [low containsString:@"travelmode=motorcycle"]) {
        modeHint = @(MNTransportMotorbike);
    } else if ([low containsString:@"!3e2"] || [low containsString:@"travelmode=walking"] || [low containsString:@"dirflg=w"]) {
        modeHint = @(MNTransportWalking);
    }

    BOOL isDir = [low containsString:@"/maps/dir"] || [low containsString:@"daddr="] || [low containsString:@"destination="];
    NSURLComponents *comps = [NSURLComponents componentsWithString:urlStr];

    if (isDir) {
        for (NSURLQueryItem *qi in comps.queryItems) {
            NSString *k = qi.name.lowercaseString;
            if (([k isEqualToString:@"destination"] || [k isEqualToString:@"daddr"]) && qi.value.length > 0) {
                NSString *v = [qi.value stringByReplacingOccurrencesOfString:@"+" withString:@" "];
                CLLocationCoordinate2D c;
                if ([self matchLatLng:@"^\\s*\\(?(-?\\d{1,2}\\.\\d+)\\s*,\\s*(-?\\d{1,3}\\.\\d+)\\)?\\s*$" inText:v latIdx:1 lngIdx:2 lastMatch:NO outCoord:&c]) {
                    completion(fallbackTitle ?: @"Điểm đến Google Maps", c, modeHint, nil);
                    return;
                }
                [self searchPlace:v nearCenter:center hasCenter:hasCenter modeNumber:modeHint overrideTitle:fallbackTitle completion:completion];
                return;
            }
        }

        NSString *seg = [self lastDirSegment:urlStr];
        CLLocationCoordinate2D dummy;
        BOOL segIsCoord = seg && [self matchLatLng:@"^\\s*\\(?(-?\\d{1,2}\\.\\d+)\\s*,\\s*(-?\\d{1,3}\\.\\d+)\\)?\\s*$" inText:seg latIdx:1 lngIdx:2 lastMatch:NO outCoord:&dummy];
        NSString *bestTitle = (!segIsCoord && seg.length > 0) ? [self cleanTitle:seg] : (fallbackTitle ?: @"Điểm đến Google Maps");

        // Last !1d<LNG>!2d<LAT> in /maps/dir/ is ALWAYS the final destination!
        CLLocationCoordinate2D dataCoord;
        if ([self matchLatLng:@"!1d(-?\\d{1,3}\\.\\d+)!2d(-?\\d{1,2}\\.\\d+)" inText:urlStr latIdx:2 lngIdx:1 lastMatch:YES outCoord:&dataCoord]) {
            completion(bestTitle, dataCoord, modeHint, nil);
            return;
        }
        if ([self matchLatLng:@"!3d(-?\\d{1,2}\\.\\d+)!4d(-?\\d{1,3}\\.\\d+)" inText:urlStr latIdx:1 lngIdx:2 lastMatch:YES outCoord:&dataCoord]) {
            completion(bestTitle, dataCoord, modeHint, nil);
            return;
        }
        if (segIsCoord) {
            completion(fallbackTitle ?: @"Điểm đến Google Maps", dummy, modeHint, nil);
            return;
        }
        if (seg.length > 0) {
            [self searchPlace:[self cleanTitle:seg] nearCenter:center hasCenter:hasCenter modeNumber:modeHint overrideTitle:fallbackTitle completion:completion];
            return;
        }
    }

    // Place URL (!3dLAT!4dLNG or ?q= or @lat,lng)
    CLLocationCoordinate2D placeCoord;
    if ([self matchLatLng:@"!3d(-?\\d{1,2}\\.\\d+)!4d(-?\\d{1,3}\\.\\d+)" inText:urlStr latIdx:1 lngIdx:2 lastMatch:YES outCoord:&placeCoord] ||
        [self matchLatLng:@"[?&](?:q|ll|query|center)=(-?\\d{1,2}\\.\\d+)[,+](-?\\d{1,3}\\.\\d+)" inText:urlStr latIdx:1 lngIdx:2 lastMatch:NO outCoord:&placeCoord] ||
        [self matchLatLng:@"@(-?\\d{1,2}\\.\\d+),(-?\\d{1,3}\\.\\d+)" inText:urlStr latIdx:1 lngIdx:2 lastMatch:NO outCoord:&placeCoord]) {
        NSString *pName = fallbackTitle;
        if (!pName) {
            NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"/maps/place/([^/@?]+)" options:0 error:nil];
            NSTextCheckingResult *m = [re firstMatchInString:urlStr options:0 range:NSMakeRange(0, urlStr.length)];
            if (m && m.numberOfRanges >= 2) pName = [self cleanTitle:[urlStr substringWithRange:[m rangeAtIndex:1]]];
        }
        completion(pName ?: @"Địa điểm Google Maps", placeCoord, modeHint, nil);
        return;
    }

    for (NSURLQueryItem *qi in comps.queryItems) {
        if (([qi.name isEqualToString:@"q"] || [qi.name isEqualToString:@"query"]) && qi.value.length > 0) {
            [self searchPlace:[self cleanTitle:qi.value] nearCenter:center hasCenter:hasCenter modeNumber:modeHint overrideTitle:fallbackTitle completion:completion];
            return;
        }
    }

    if (fallbackTitle.length > 0) {
        [self searchPlace:fallbackTitle nearCenter:center hasCenter:hasCenter modeNumber:modeHint overrideTitle:fallbackTitle completion:completion];
    } else {
        NSError *e = [NSError errorWithDomain:@"MiNavi" code:400 userInfo:@{NSLocalizedDescriptionKey: @"Không đọc được toạ độ từ đường link chia sẻ."}];
        completion(nil, kCLLocationCoordinate2DInvalid, nil, e);
    }
}

+ (void)resolveText:(NSString *)rawText
         nearCenter:(CLLocationCoordinate2D)center
          hasCenter:(BOOL)hasCenter
         completion:(void (^)(NSString *, CLLocationCoordinate2D, NSNumber *, NSError *))completion {
    NSString *trimmed = [rawText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) {
        NSError *e = [NSError errorWithDomain:@"MiNavi" code:400 userInfo:@{NSLocalizedDescriptionKey: @"Nội dung tìm kiếm trống."}];
        completion(nil, kCLLocationCoordinate2DInvalid, nil, e);
        return;
    }

    NSString *hintTitle = [self extractTitleFromShareText:trimmed];
    CLLocationCoordinate2D direct;
    if ([self matchLatLng:@"^\\s*\\(?(-?\\d{1,2}\\.\\d+)\\s*,\\s*(-?\\d{1,3}\\.\\d+)\\)?\\s*$" inText:trimmed latIdx:1 lngIdx:2 lastMatch:NO outCoord:&direct]) {
        completion(hintTitle ?: @"Điểm đã ghim", direct, nil, nil);
        return;
    }

    NSDataDetector *det = [NSDataDetector dataDetectorWithTypes:NSTextCheckingTypeLink error:nil];
    NSURL *foundURL = [det firstMatchInString:trimmed options:0 range:NSMakeRange(0, trimmed.length)].URL;
    if (foundURL) {
        NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:foundURL cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:8.0];
        [req setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1" forHTTPHeaderField:@"User-Agent"];
        [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
            NSString *expanded = resp.URL.absoluteString ?: foundURL.absoluteString;
            if ([expanded containsString:@"goo.gl"] && data.length > 0) {
                NSString *html = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
                if (html) {
                    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"https://(?:www\\.)?google\\.com/maps/[^\"'\\s<>]+" options:0 error:nil];
                    NSTextCheckingResult *m = [re firstMatchInString:html options:0 range:NSMakeRange(0, html.length)];
                    if (m) expanded = [[html substringWithRange:m.range] stringByReplacingOccurrencesOfString:@"&amp;" withString:@"&"];
                }
            }
            NSString *decoded = [expanded stringByRemovingPercentEncoding] ?: expanded;
            dispatch_async(dispatch_get_main_queue(), ^{
                [self resolveExpandedURL:decoded fallbackTitle:hintTitle nearCenter:center hasCenter:hasCenter completion:completion];
            });
        }] resume];
        return;
    }

    [self searchPlace:(hintTitle ?: trimmed) nearCenter:center hasCenter:hasCenter modeNumber:nil overrideTitle:nil completion:completion];
}

@end

// ============================================================================
// Main View Controller
// ============================================================================
@interface MNMainViewController : UIViewController <MKMapViewDelegate, CLLocationManagerDelegate, UITextFieldDelegate, MKLocalSearchCompleterDelegate, UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) MKMapView *mapView;
@property (nonatomic, strong) CLLocationManager *locManager;
@property (nonatomic, strong) CLLocation *userLocation;
@property (nonatomic, strong) MKLocalSearchCompleter *completer;
@property (nonatomic, strong) NSArray<MKLocalSearchCompletion *> *suggestions;

// UI Containers
@property (nonatomic, strong) UIView *searchPanel;
@property (nonatomic, strong) UITextField *searchField;
@property (nonatomic, strong) UITableView *suggestTable;
@property (nonatomic, strong) UISegmentedControl *modeControl;
@property (nonatomic, strong) UIScrollView *savedScroll;

@property (nonatomic, strong) UIView *previewCard;
@property (nonatomic, strong) UILabel *previewTitleLbl;
@property (nonatomic, strong) UILabel *previewMetaLbl;

@property (nonatomic, strong) UIView *navTopHUD;
@property (nonatomic, strong) UIImageView *hudArrowImg;
@property (nonatomic, strong) UILabel *hudDistLbl;
@property (nonatomic, strong) UILabel *hudStreetLbl;
@property (nonatomic, strong) UILabel *hudNextLbl;

@property (nonatomic, strong) UIView *navBottomBar;
@property (nonatomic, strong) UILabel *navEtaLbl;
@property (nonatomic, strong) UILabel *navRemainLbl;
@property (nonatomic, strong) UILabel *speedLbl;
@property (nonatomic, strong) UIButton *voiceBtn;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;

// Route & Navigation State
@property (nonatomic, assign) MNTransportMode transportMode;
@property (nonatomic, strong) MKPolyline *activePolyline;
@property (nonatomic, strong) NSArray<MNNavStep *> *steps;
@property (nonatomic, copy) NSString *destName;
@property (nonatomic, assign) CLLocationCoordinate2D destCoord;
@property (nonatomic, assign) CLLocationDistance totalDistance;
@property (nonatomic, assign) NSTimeInterval totalTime;

@property (nonatomic, assign) BOOL isNavigating;
@property (nonatomic, assign) BOOL isSimulating;
@property (nonatomic, assign) NSInteger currentStepIdx;
@property (nonatomic, assign) BOOL announcedPrep;
@property (nonatomic, assign) BOOL announcedNow;
@property (nonatomic, assign) NSInteger offRouteStrikes;
@property (nonatomic, strong) NSDate *lastRerouteDate;
@property (nonatomic, strong) NSTimer *simTimer;
@property (nonatomic, strong) NSArray<CLLocation *> *simLocations;
@property (nonatomic, assign) NSInteger simIdx;

- (void)handleIncomingShareText:(NSString *)text autoStart:(BOOL)autoStart;
@end

@implementation MNMainViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.transportMode = MNTransportMotorbike;
    self.lastRerouteDate = [NSDate distantPast];

    [self setupMap];
    [self setupLocationAndCompleter];
    [self setupSearchUI];
    [self setupPreviewCard];
    [self setupActiveNavUI];
    [self setupFloatingButtons];
    [self reloadSavedChips];

    [[MNNotificationManager shared] requestPermission];
}

- (UIColor *)emeraldColor {
    return [UIColor colorWithRed:0.082 green:0.502 blue:0.239 alpha:1.0];
}

- (void)setupMap {
    self.mapView = [[MKMapView alloc] initWithFrame:self.view.bounds];
    self.mapView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.mapView.delegate = self;
    self.mapView.showsUserLocation = YES;
    self.mapView.showsTraffic = YES;
    self.mapView.showsCompass = YES;
    MKCoordinateRegion vn = MKCoordinateRegionMakeWithDistance(CLLocationCoordinate2DMake(10.776889, 106.700806), 6000, 6000);
    [self.mapView setRegion:vn animated:NO];
    [self.view addSubview:self.mapView];
}

- (void)setupLocationAndCompleter {
    self.locManager = [[CLLocationManager alloc] init];
    self.locManager.delegate = self;
    self.locManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation;
    self.locManager.distanceFilter = 5.0;
    [self.locManager requestAlwaysAuthorization];
    [self.locManager startUpdatingLocation];

    self.completer = [[MKLocalSearchCompleter alloc] init];
    self.completer.delegate = self;
    self.completer.resultTypes = MKLocalSearchCompleterResultTypeAddress | MKLocalSearchCompleterResultTypePointOfInterest;
}

- (void)setupSearchUI {
    self.searchPanel = [[UIView alloc] init];
    self.searchPanel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.searchPanel];

    UIView *barBox = [[UIView alloc] init];
    barBox.translatesAutoresizingMaskIntoConstraints = NO;
    barBox.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    barBox.layer.cornerRadius = 14;
    barBox.layer.shadowColor = [UIColor blackColor].CGColor;
    barBox.layer.shadowOpacity = 0.14;
    barBox.layer.shadowRadius = 6;
    barBox.layer.shadowOffset = CGSizeMake(0, 3);
    [self.searchPanel addSubview:barBox];

    self.searchField = [[UITextField alloc] init];
    self.searchField.translatesAutoresizingMaskIntoConstraints = NO;
    self.searchField.placeholder = @"Tìm nơi đến hoặc dán link Google Maps...";
    self.searchField.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    self.searchField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.searchField.returnKeyType = UIReturnKeySearch;
    self.searchField.delegate = self;
    [self.searchField addTarget:self action:@selector(onSearchTextChanged) forControlEvents:UIControlEventEditingChanged];
    [barBox addSubview:self.searchField];

    UIButton *bandBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    bandBtn.translatesAutoresizingMaskIntoConstraints = NO;
    bandBtn.backgroundColor = [self emeraldColor];
    bandBtn.tintColor = [UIColor whiteColor];
    bandBtn.layer.cornerRadius = 14;
    [bandBtn setImage:[UIImage systemImageNamed:@"applewatch.radiowaves.left.and.right"] forState:UIControlStateNormal];
    [bandBtn addTarget:self action:@selector(openMiBandHelp) forControlEvents:UIControlEventTouchUpInside];
    [self.searchPanel addSubview:bandBtn];

    self.modeControl = [[UISegmentedControl alloc] initWithItems:@[@"🛵 Xe máy (Né CT)", @"🚗 Ô tô", @"🚶 Đi bộ"]];
    self.modeControl.translatesAutoresizingMaskIntoConstraints = NO;
    self.modeControl.selectedSegmentIndex = 0;
    self.modeControl.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    [self.modeControl addTarget:self action:@selector(onModeChanged) forControlEvents:UIControlEventValueChanged];
    [self.searchPanel addSubview:self.modeControl];

    UIButton *pasteBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    pasteBtn.translatesAutoresizingMaskIntoConstraints = NO;
    pasteBtn.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    pasteBtn.layer.cornerRadius = 14;
    [pasteBtn setTitle:@"📋 Dán link Zalo / Google Maps" forState:UIControlStateNormal];
    [pasteBtn setTitleColor:[self emeraldColor] forState:UIControlStateNormal];
    pasteBtn.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [pasteBtn addTarget:self action:@selector(onPasteLinkTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.searchPanel addSubview:pasteBtn];

    self.savedScroll = [[UIScrollView alloc] init];
    self.savedScroll.translatesAutoresizingMaskIntoConstraints = NO;
    self.savedScroll.showsHorizontalScrollIndicator = NO;
    [self.searchPanel addSubview:self.savedScroll];

    self.suggestTable = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.suggestTable.translatesAutoresizingMaskIntoConstraints = NO;
    self.suggestTable.layer.cornerRadius = 14;
    self.suggestTable.hidden = YES;
    self.suggestTable.dataSource = self;
    self.suggestTable.delegate = self;
    [self.view addSubview:self.suggestTable];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.searchPanel.topAnchor constraintEqualToAnchor:safe.topAnchor constant:6],
        [self.searchPanel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [self.searchPanel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12],

        [barBox.topAnchor constraintEqualToAnchor:self.searchPanel.topAnchor],
        [barBox.leadingAnchor constraintEqualToAnchor:self.searchPanel.leadingAnchor],
        [barBox.trailingAnchor constraintEqualToAnchor:bandBtn.leadingAnchor constant:-8],
        [barBox.heightAnchor constraintEqualToConstant:46],

        [self.searchField.leadingAnchor constraintEqualToAnchor:barBox.leadingAnchor constant:12],
        [self.searchField.trailingAnchor constraintEqualToAnchor:barBox.trailingAnchor constant:-8],
        [self.searchField.centerYAnchor constraintEqualToAnchor:barBox.centerYAnchor],

        [bandBtn.topAnchor constraintEqualToAnchor:self.searchPanel.topAnchor],
        [bandBtn.trailingAnchor constraintEqualToAnchor:self.searchPanel.trailingAnchor],
        [bandBtn.widthAnchor constraintEqualToConstant:46],
        [bandBtn.heightAnchor constraintEqualToConstant:46],

        [self.modeControl.topAnchor constraintEqualToAnchor:barBox.bottomAnchor constant:8],
        [self.modeControl.leadingAnchor constraintEqualToAnchor:self.searchPanel.leadingAnchor],
        [self.modeControl.trailingAnchor constraintEqualToAnchor:self.searchPanel.trailingAnchor],
        [self.modeControl.heightAnchor constraintEqualToConstant:32],

        [pasteBtn.topAnchor constraintEqualToAnchor:self.modeControl.bottomAnchor constant:8],
        [pasteBtn.leadingAnchor constraintEqualToAnchor:self.searchPanel.leadingAnchor],
        [pasteBtn.heightAnchor constraintEqualToConstant:32],
        [pasteBtn.widthAnchor constraintEqualToConstant:215],

        [self.savedScroll.topAnchor constraintEqualToAnchor:pasteBtn.bottomAnchor constant:6],
        [self.savedScroll.leadingAnchor constraintEqualToAnchor:self.searchPanel.leadingAnchor],
        [self.savedScroll.trailingAnchor constraintEqualToAnchor:self.searchPanel.trailingAnchor],
        [self.savedScroll.heightAnchor constraintEqualToConstant:34],
        [self.savedScroll.bottomAnchor constraintEqualToAnchor:self.searchPanel.bottomAnchor],

        [self.suggestTable.topAnchor constraintEqualToAnchor:barBox.bottomAnchor constant:6],
        [self.suggestTable.leadingAnchor constraintEqualToAnchor:self.searchPanel.leadingAnchor],
        [self.suggestTable.trailingAnchor constraintEqualToAnchor:self.searchPanel.trailingAnchor],
        [self.suggestTable.heightAnchor constraintEqualToConstant:250]
    ]];
}

- (void)setupPreviewCard {
    self.previewCard = [[UIView alloc] init];
    self.previewCard.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewCard.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    self.previewCard.layer.cornerRadius = 22;
    self.previewCard.layer.shadowColor = [UIColor blackColor].CGColor;
    self.previewCard.layer.shadowOpacity = 0.18;
    self.previewCard.layer.shadowRadius = 10;
    self.previewCard.hidden = YES;
    [self.view addSubview:self.previewCard];

    self.previewTitleLbl = [[UILabel alloc] init];
    self.previewTitleLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewTitleLbl.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    self.previewTitleLbl.numberOfLines = 2;
    [self.previewCard addSubview:self.previewTitleLbl];

    self.previewMetaLbl = [[UILabel alloc] init];
    self.previewMetaLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewMetaLbl.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    self.previewMetaLbl.textColor = [self emeraldColor];
    [self.previewCard addSubview:self.previewMetaLbl];

    UIButton *saveBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    saveBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [saveBtn setImage:[UIImage systemImageNamed:@"star.circle.fill"] forState:UIControlStateNormal];
    saveBtn.tintColor = [UIColor systemOrangeColor];
    [saveBtn addTarget:self action:@selector(onSavePlaceTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.previewCard addSubview:saveBtn];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    closeBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [closeBtn setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
    closeBtn.tintColor = [UIColor secondaryLabelColor];
    [closeBtn addTarget:self action:@selector(clearRoute) forControlEvents:UIControlEventTouchUpInside];
    [self.previewCard addSubview:closeBtn];

    UIButton *simBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    simBtn.translatesAutoresizingMaskIntoConstraints = NO;
    simBtn.backgroundColor = [[self emeraldColor] colorWithAlphaComponent:0.14];
    [simBtn setTitle:@"⌚ Thử lên Band" forState:UIControlStateNormal];
    [simBtn setTitleColor:[self emeraldColor] forState:UIControlStateNormal];
    simBtn.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    simBtn.layer.cornerRadius = 14;
    [simBtn addTarget:self action:@selector(startSimulation) forControlEvents:UIControlEventTouchUpInside];
    [self.previewCard addSubview:simBtn];

    UIButton *goBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    goBtn.translatesAutoresizingMaskIntoConstraints = NO;
    goBtn.backgroundColor = [self emeraldColor];
    [goBtn setTitle:@"▶  BẮT ĐẦU DẪN ĐƯỜNG" forState:UIControlStateNormal];
    [goBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    goBtn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
    goBtn.layer.cornerRadius = 14;
    [goBtn addTarget:self action:@selector(startRealNavigation) forControlEvents:UIControlEventTouchUpInside];
    [self.previewCard addSubview:goBtn];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.previewCard.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [self.previewCard.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12],
        [self.previewCard.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-8],

        [self.previewTitleLbl.topAnchor constraintEqualToAnchor:self.previewCard.topAnchor constant:16],
        [self.previewTitleLbl.leadingAnchor constraintEqualToAnchor:self.previewCard.leadingAnchor constant:16],
        [self.previewTitleLbl.trailingAnchor constraintEqualToAnchor:saveBtn.leadingAnchor constant:-8],

        [saveBtn.topAnchor constraintEqualToAnchor:self.previewCard.topAnchor constant:14],
        [saveBtn.trailingAnchor constraintEqualToAnchor:closeBtn.leadingAnchor constant:-8],
        [saveBtn.widthAnchor constraintEqualToConstant:34],
        [saveBtn.heightAnchor constraintEqualToConstant:34],

        [closeBtn.topAnchor constraintEqualToAnchor:self.previewCard.topAnchor constant:14],
        [closeBtn.trailingAnchor constraintEqualToAnchor:self.previewCard.trailingAnchor constant:-14],
        [closeBtn.widthAnchor constraintEqualToConstant:34],
        [closeBtn.heightAnchor constraintEqualToConstant:34],

        [self.previewMetaLbl.topAnchor constraintEqualToAnchor:self.previewTitleLbl.bottomAnchor constant:6],
        [self.previewMetaLbl.leadingAnchor constraintEqualToAnchor:self.previewCard.leadingAnchor constant:16],
        [self.previewMetaLbl.trailingAnchor constraintEqualToAnchor:self.previewCard.trailingAnchor constant:-16],

        [simBtn.topAnchor constraintEqualToAnchor:self.previewMetaLbl.bottomAnchor constant:14],
        [simBtn.leadingAnchor constraintEqualToAnchor:self.previewCard.leadingAnchor constant:16],
        [simBtn.widthAnchor constraintEqualToConstant:132],
        [simBtn.heightAnchor constraintEqualToConstant:48],
        [simBtn.bottomAnchor constraintEqualToAnchor:self.previewCard.bottomAnchor constant:-16],

        [goBtn.topAnchor constraintEqualToAnchor:simBtn.topAnchor],
        [goBtn.leadingAnchor constraintEqualToAnchor:simBtn.trailingAnchor constant:10],
        [goBtn.trailingAnchor constraintEqualToAnchor:self.previewCard.trailingAnchor constant:-16],
        [goBtn.heightAnchor constraintEqualToConstant:48]
    ]];
}

- (void)setupActiveNavUI {
    self.navTopHUD = [[UIView alloc] init];
    self.navTopHUD.translatesAutoresizingMaskIntoConstraints = NO;
    self.navTopHUD.backgroundColor = [self emeraldColor];
    self.navTopHUD.layer.cornerRadius = 20;
    self.navTopHUD.hidden = YES;
    [self.view addSubview:self.navTopHUD];

    self.hudArrowImg = [[UIImageView alloc] init];
    self.hudArrowImg.translatesAutoresizingMaskIntoConstraints = NO;
    self.hudArrowImg.tintColor = [UIColor whiteColor];
    self.hudArrowImg.contentMode = UIViewContentModeScaleAspectFit;
    [self.navTopHUD addSubview:self.hudArrowImg];

    self.hudDistLbl = [[UILabel alloc] init];
    self.hudDistLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.hudDistLbl.font = [UIFont systemFontOfSize:30 weight:UIFontWeightHeavy];
    self.hudDistLbl.textColor = [UIColor whiteColor];
    [self.navTopHUD addSubview:self.hudDistLbl];

    self.hudStreetLbl = [[UILabel alloc] init];
    self.hudStreetLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.hudStreetLbl.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    self.hudStreetLbl.textColor = [UIColor colorWithWhite:1.0 alpha:0.95];
    self.hudStreetLbl.numberOfLines = 2;
    [self.navTopHUD addSubview:self.hudStreetLbl];

    self.hudNextLbl = [[UILabel alloc] init];
    self.hudNextLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.hudNextLbl.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.hudNextLbl.textColor = [UIColor colorWithWhite:1.0 alpha:0.85];
    [self.navTopHUD addSubview:self.hudNextLbl];

    self.navBottomBar = [[UIView alloc] init];
    self.navBottomBar.translatesAutoresizingMaskIntoConstraints = NO;
    self.navBottomBar.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    self.navBottomBar.layer.cornerRadius = 22;
    self.navBottomBar.hidden = YES;
    [self.view addSubview:self.navBottomBar];

    self.navEtaLbl = [[UILabel alloc] init];
    self.navEtaLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.navEtaLbl.font = [UIFont systemFontOfSize:22 weight:UIFontWeightBold];
    self.navEtaLbl.textColor = [self emeraldColor];
    [self.navBottomBar addSubview:self.navEtaLbl];

    self.navRemainLbl = [[UILabel alloc] init];
    self.navRemainLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.navRemainLbl.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.navRemainLbl.textColor = [UIColor secondaryLabelColor];
    [self.navBottomBar addSubview:self.navRemainLbl];

    UIButton *stopBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    stopBtn.translatesAutoresizingMaskIntoConstraints = NO;
    stopBtn.backgroundColor = [UIColor systemRedColor];
    [stopBtn setTitle:@"Kết thúc" forState:UIControlStateNormal];
    [stopBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    stopBtn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
    stopBtn.layer.cornerRadius = 14;
    [stopBtn addTarget:self action:@selector(stopNavigation) forControlEvents:UIControlEventTouchUpInside];
    [self.navBottomBar addSubview:stopBtn];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.navTopHUD.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
        [self.navTopHUD.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [self.navTopHUD.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12],

        [self.hudArrowImg.leadingAnchor constraintEqualToAnchor:self.navTopHUD.leadingAnchor constant:16],
        [self.hudArrowImg.topAnchor constraintEqualToAnchor:self.navTopHUD.topAnchor constant:18],
        [self.hudArrowImg.widthAnchor constraintEqualToConstant:46],
        [self.hudArrowImg.heightAnchor constraintEqualToConstant:46],

        [self.hudDistLbl.topAnchor constraintEqualToAnchor:self.navTopHUD.topAnchor constant:14],
        [self.hudDistLbl.leadingAnchor constraintEqualToAnchor:self.hudArrowImg.trailingAnchor constant:14],
        [self.hudDistLbl.trailingAnchor constraintEqualToAnchor:self.navTopHUD.trailingAnchor constant:-16],

        [self.hudStreetLbl.topAnchor constraintEqualToAnchor:self.hudDistLbl.bottomAnchor constant:2],
        [self.hudStreetLbl.leadingAnchor constraintEqualToAnchor:self.hudDistLbl.leadingAnchor],
        [self.hudStreetLbl.trailingAnchor constraintEqualToAnchor:self.navTopHUD.trailingAnchor constant:-16],

        [self.hudNextLbl.topAnchor constraintEqualToAnchor:self.hudStreetLbl.bottomAnchor constant:8],
        [self.hudNextLbl.leadingAnchor constraintEqualToAnchor:self.navTopHUD.leadingAnchor constant:16],
        [self.hudNextLbl.trailingAnchor constraintEqualToAnchor:self.navTopHUD.trailingAnchor constant:-16],
        [self.hudNextLbl.bottomAnchor constraintEqualToAnchor:self.navTopHUD.bottomAnchor constant:-12],

        [self.navBottomBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [self.navBottomBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12],
        [self.navBottomBar.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-8],

        [self.navEtaLbl.topAnchor constraintEqualToAnchor:self.navBottomBar.topAnchor constant:14],
        [self.navEtaLbl.leadingAnchor constraintEqualToAnchor:self.navBottomBar.leadingAnchor constant:16],
        [self.navRemainLbl.topAnchor constraintEqualToAnchor:self.navEtaLbl.bottomAnchor constant:2],
        [self.navRemainLbl.leadingAnchor constraintEqualToAnchor:self.navBottomBar.leadingAnchor constant:16],
        [self.navRemainLbl.bottomAnchor constraintEqualToAnchor:self.navBottomBar.bottomAnchor constant:-14],

        [stopBtn.centerYAnchor constraintEqualToAnchor:self.navBottomBar.centerYAnchor],
        [stopBtn.trailingAnchor constraintEqualToAnchor:self.navBottomBar.trailingAnchor constant:-16],
        [stopBtn.widthAnchor constraintEqualToConstant:104],
        [stopBtn.heightAnchor constraintEqualToConstant:44]
    ]];
}

- (void)setupFloatingButtons {
    self.speedLbl = [[UILabel alloc] init];
    self.speedLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.speedLbl.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    self.speedLbl.textAlignment = NSTextAlignmentCenter;
    self.speedLbl.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
    self.speedLbl.text = @"0\nkm/h";
    self.speedLbl.numberOfLines = 2;
    self.speedLbl.layer.cornerRadius = 28;
    self.speedLbl.layer.borderWidth = 2.5;
    self.speedLbl.layer.borderColor = [self emeraldColor].CGColor;
    self.speedLbl.layer.masksToBounds = YES;
    self.speedLbl.hidden = YES;
    [self.view addSubview:self.speedLbl];

    self.voiceBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.voiceBtn.translatesAutoresizingMaskIntoConstraints = NO;
    self.voiceBtn.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    self.voiceBtn.tintColor = [self emeraldColor];
    self.voiceBtn.layer.cornerRadius = 22;
    [self.voiceBtn setImage:[UIImage systemImageNamed:@"speaker.wave.2.fill"] forState:UIControlStateNormal];
    [self.voiceBtn addTarget:self action:@selector(toggleVoice) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.voiceBtn];

    UIButton *locBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    locBtn.translatesAutoresizingMaskIntoConstraints = NO;
    locBtn.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    locBtn.tintColor = [self emeraldColor];
    locBtn.layer.cornerRadius = 22;
    [locBtn setImage:[UIImage systemImageNamed:@"location.fill"] forState:UIControlStateNormal];
    [locBtn addTarget:self action:@selector(recenterMap) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:locBtn];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    self.spinner.translatesAutoresizingMaskIntoConstraints = NO;
    self.spinner.color = [self emeraldColor];
    self.spinner.hidesWhenStopped = YES;
    [self.view addSubview:self.spinner];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [locBtn.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [locBtn.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-185],
        [locBtn.widthAnchor constraintEqualToConstant:44],
        [locBtn.heightAnchor constraintEqualToConstant:44],

        [self.voiceBtn.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [self.voiceBtn.bottomAnchor constraintEqualToAnchor:locBtn.topAnchor constant:-10],
        [self.voiceBtn.widthAnchor constraintEqualToConstant:44],
        [self.voiceBtn.heightAnchor constraintEqualToConstant:44],

        [self.speedLbl.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [self.speedLbl.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-185],
        [self.speedLbl.widthAnchor constraintEqualToConstant:56],
        [self.speedLbl.heightAnchor constraintEqualToConstant:56],

        [self.spinner.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.spinner.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor]
    ]];
}

// ============================================================================
// Saved Places (1-Tap Chips for Wife)
// ============================================================================
- (NSArray<NSDictionary *> *)savedPlaces {
    return [[NSUserDefaults standardUserDefaults] arrayForKey:@"minavi.saved.v1"] ?: @[];
}

- (void)reloadSavedChips {
    for (UIView *sub in self.savedScroll.subviews) [sub removeFromSuperview];
    NSArray<NSDictionary *> *list = [self savedPlaces];
    CGFloat x = 0;
    for (NSInteger i = 0; i < (NSInteger)list.count; i++) {
        NSDictionary *item = list[i];
        UIButton *chip = [UIButton buttonWithType:UIButtonTypeSystem];
        NSString *title = [NSString stringWithFormat:@"⭐ %@", item[@"name"] ?: @"Địa điểm"];
        [chip setTitle:title forState:UIControlStateNormal];
        [chip setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
        chip.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
        chip.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
        chip.layer.cornerRadius = 15;
        chip.tag = i;
        [chip sizeToFit];
        CGFloat w = chip.bounds.size.width + 22;
        chip.frame = CGRectMake(x, 2, w, 30);
        [chip addTarget:self action:@selector(onSavedChipTapped:) forControlEvents:UIControlEventTouchUpInside];
        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(onSavedChipLongPressed:)];
        [chip addGestureRecognizer:lp];
        [self.savedScroll addSubview:chip];
        x += w + 8;
    }
    self.savedScroll.contentSize = CGSizeMake(x, 34);
}

- (void)onSavedChipTapped:(UIButton *)sender {
    NSArray<NSDictionary *> *list = [self savedPlaces];
    if (sender.tag >= 0 && sender.tag < (NSInteger)list.count) {
        NSDictionary *d = list[sender.tag];
        CLLocationCoordinate2D c = CLLocationCoordinate2DMake([d[@"lat"] doubleValue], [d[@"lng"] doubleValue]);
        [self calculateRouteTo:c name:d[@"name"] autoStart:NO];
    }
}

- (void)onSavedChipLongPressed:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan) return;
    NSInteger idx = gr.view.tag;
    NSMutableArray *list = [[self savedPlaces] mutableCopy];
    if (idx >= 0 && idx < (NSInteger)list.count) {
        NSString *nm = list[idx][@"name"];
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Xoá địa điểm đã lưu?" message:nm preferredStyle:UIAlertControllerStyleAlert];
        [ac addAction:[UIAlertAction actionWithTitle:@"Xoá" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
            [list removeObjectAtIndex:idx];
            [[NSUserDefaults standardUserDefaults] setObject:list forKey:@"minavi.saved.v1"];
            [self reloadSavedChips];
        }]];
        [ac addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:ac animated:YES completion:nil];
    }
}

- (void)onSavePlaceTapped {
    if (self.destName.length == 0) return;
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Lưu địa điểm 1 chạm"
                                                                message:@"Đặt tên dễ nhớ (VD: Nhà mình, Công ty, Chợ...)"
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = self.destName; }];
    [ac addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *nm = ac.textFields.firstObject.text;
        if (nm.length == 0) nm = self.destName;
        NSMutableArray *list = [[self savedPlaces] mutableCopy];
        [list insertObject:@{@"name": nm, @"lat": @(self.destCoord.latitude), @"lng": @(self.destCoord.longitude)} atIndex:0];
        [[NSUserDefaults standardUserDefaults] setObject:list forKey:@"minavi.saved.v1"];
        [self reloadSavedChips];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

// ============================================================================
// Search, Paste & Google Maps Share Handling
// ============================================================================
- (void)onSearchTextChanged {
    NSString *q = [self.searchField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (q.length == 0) {
        self.suggestions = @[];
        self.suggestTable.hidden = YES;
        [self.suggestTable reloadData];
    } else {
        self.completer.queryFragment = q;
    }
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    self.suggestTable.hidden = YES;
    [self handleIncomingShareText:textField.text autoStart:NO];
    return YES;
}

- (void)completerDidUpdateResults:(MKLocalSearchCompleter *)completer {
    NSInteger count = MIN(7, (NSInteger)completer.results.count);
    self.suggestions = [completer.results subarrayWithRange:NSMakeRange(0, count)];
    self.suggestTable.hidden = (self.suggestions.count == 0 || !self.searchField.isFirstResponder);
    [self.suggestTable reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.suggestions.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"c"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"c"];
    MKLocalSearchCompletion *item = self.suggestions[indexPath.row];
    cell.textLabel.text = item.title;
    cell.detailTextLabel.text = item.subtitle;
    cell.imageView.image = [UIImage systemImageNamed:@"mappin.circle.fill"];
    cell.imageView.tintColor = [self emeraldColor];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    MKLocalSearchCompletion *item = self.suggestions[indexPath.row];
    self.suggestTable.hidden = YES;
    [self.searchField resignFirstResponder];
    self.searchField.text = item.title;

    [self.spinner startAnimating];
    MKLocalSearchRequest *req = [[MKLocalSearchRequest alloc] initWithCompletion:item];
    [[[MKLocalSearch alloc] initWithRequest:req] startWithCompletionHandler:^(MKLocalSearchResponse *resp, NSError *err) {
        [self.spinner stopAnimating];
        MKMapItem *first = resp.mapItems.firstObject;
        if (first) {
            [self calculateRouteTo:first.placemark.coordinate name:(first.name ?: item.title) autoStart:NO];
        }
    }];
}

- (void)onPasteLinkTapped {
    NSString *clip = [UIPasteboard generalPasteboard].string;
    if (clip.length == 0) {
        [self showAlert:@"Bộ nhớ tạm trống" message:@"Hãy sao chép link vị trí hoặc chỉ đường từ Zalo / Google Maps trước."];
        return;
    }
    self.searchField.text = clip;
    [self handleIncomingShareText:clip autoStart:NO];
}

- (void)handleIncomingShareText:(NSString *)text autoStart:(BOOL)autoStart {
    if (text.length == 0) return;
    if (self.isNavigating) [self stopNavigation];
    [self.searchField resignFirstResponder];
    self.suggestTable.hidden = YES;
    [self.spinner startAnimating];

    BOOL hasLoc = (self.userLocation != nil);
    CLLocationCoordinate2D center = hasLoc ? self.userLocation.coordinate : CLLocationCoordinate2DMake(10.776889, 106.700806);

    [MNGoogleShareResolver resolveText:text nearCenter:center hasCenter:hasLoc completion:^(NSString *name, CLLocationCoordinate2D coord, NSNumber *modeHint, NSError *error) {
        [self.spinner stopAnimating];
        if (error || !CLLocationCoordinate2DIsValid(coord)) {
            [self showAlert:@"Không tìm được điểm đến" message:(error.localizedDescription ?: @"Vui lòng kiểm tra lại địa chỉ hoặc đường link.")];
            return;
        }
        if (modeHint != nil) {
            self.transportMode = (MNTransportMode)modeHint.integerValue;
            self.modeControl.selectedSegmentIndex = self.transportMode;
        }
        self.searchField.text = name;
        [self calculateRouteTo:coord name:name autoStart:autoStart];
    }];
}

- (void)onModeChanged {
    self.transportMode = (MNTransportMode)self.modeControl.selectedSegmentIndex;
    if (self.destName.length > 0) {
        [self calculateRouteTo:self.destCoord name:self.destName autoStart:NO];
    }
}

// ============================================================================
// Motorbike-Safe Routing & Turn-by-Turn Engine
// ============================================================================
- (BOOL)routeHasRestrictedExpressway:(MKRoute *)route {
    NSArray<NSString *> *restricted = @[@"cao tốc", @"đường cao tốc", @"ct0", @"ct1", @"ct2", @"ct.", @"expressway", @"hầm thủ thiêm", @"hầm vượt sông sài gòn"];
    NSString *rn = route.name.lowercaseString ?: @"";
    for (NSString *kw in restricted) {
        if ([rn containsString:kw]) return YES;
    }
    for (MKRouteStep *st in route.steps) {
        NSString *ins = st.instructions.lowercaseString ?: @"";
        for (NSString *kw in restricted) {
            if ([ins containsString:kw]) return YES;
        }
    }
    return NO;
}

- (void)calculateRouteTo:(CLLocationCoordinate2D)dest name:(NSString *)name autoStart:(BOOL)autoStart {
    CLLocationCoordinate2D orig = self.userLocation
        ? self.userLocation.coordinate
        : CLLocationCoordinate2DMake(10.776889, 106.700806);

    MKDirectionsRequest *req = [[MKDirectionsRequest alloc] init];
    req.source = [[MKMapItem alloc] initWithPlacemark:[[MKPlacemark alloc] initWithCoordinate:orig]];
    req.destination = [[MKMapItem alloc] initWithPlacemark:[[MKPlacemark alloc] initWithCoordinate:dest]];
    req.requestsAlternateRoutes = YES;

    if (self.transportMode == MNTransportWalking) {
        req.transportType = MKDirectionsTransportTypeWalking;
    } else {
        req.transportType = MKDirectionsTransportTypeAutomobile;
        if (self.transportMode == MNTransportMotorbike) {
            if (@available(iOS 16.0, *)) {
                req.highwayPreference = MKDirectionsRoutePreferenceAvoid;
                req.tollPreference = MKDirectionsRoutePreferenceAvoid;
            }
        }
    }

    [self.spinner startAnimating];
    [[[MKDirections alloc] initWithRequest:req] calculateDirectionsWithCompletionHandler:^(MKDirectionsResponse *resp, NSError *err) {
        [self.spinner stopAnimating];
        if (resp.routes.count == 0) {
            [self showAlert:@"Không tìm thấy đường đi" message:(err.localizedDescription ?: @"Không thể tính lộ trình tới điểm này.")];
            return;
        }

        MKRoute *chosen = resp.routes.firstObject;
        if (self.transportMode == MNTransportMotorbike) {
            for (MKRoute *cand in resp.routes) {
                if (![self routeHasRestrictedExpressway:cand]) {
                    chosen = cand;
                    break;
                }
            }
        }

        self.destName = name;
        self.destCoord = dest;
        self.totalDistance = chosen.distance;
        self.totalTime = (self.transportMode == MNTransportMotorbike) ? MAX(60.0, chosen.expectedTravelTime * 0.92) : chosen.expectedTravelTime;

        NSMutableArray<MNNavStep *> *built = [NSMutableArray array];
        NSArray<MKRouteStep *> *rawSteps = chosen.steps;
        for (NSInteger i = 0; i < (NSInteger)rawSteps.count; i++) {
            MKRouteStep *rs = rawSteps[i];
            if (rs.instructions.length == 0 && rs.distance < 15.0) continue;
            MNNavStep *ns = [[MNNavStep alloc] init];
            ns.instruction = rs.instructions.length > 0 ? rs.instructions : @"Tiếp tục đi thẳng";
            ns.streetName = MNExtractStreet(ns.instruction);
            ns.distance = rs.distance;

            NSString *em, *sym, *act; BOOL arr = NO;
            MNParseManeuver(ns.instruction, (i == (NSInteger)rawSteps.count - 1), &em, &sym, &act, &arr);
            ns.bandEmoji = em; ns.sfSymbol = sym; ns.shortAction = act; ns.isArrival = arr;

            NSUInteger ptCount = rs.polyline.pointCount;
            if (ptCount > 0) {
                CLLocationCoordinate2D lastPt;
                [rs.polyline getCoordinates:&lastPt range:NSMakeRange(ptCount - 1, 1)];
                ns.targetCoord = lastPt;
            } else {
                ns.targetCoord = dest;
            }
            [built addObject:ns];
        }

        if (!built.lastObject.isArrival) {
            MNNavStep *fin = [[MNNavStep alloc] init];
            fin.instruction = [NSString stringWithFormat:@"Đến nơi: %@", name];
            fin.streetName = name;
            fin.bandEmoji = @"🏁"; fin.sfSymbol = @"flag.checkered"; fin.shortAction = @"Đến nơi";
            fin.distance = 0; fin.targetCoord = dest; fin.isArrival = YES;
            [built addObject:fin];
        }
        self.steps = built;

        [self.mapView removeOverlays:self.mapView.overlays];
        self.activePolyline = chosen.polyline;
        [self.mapView addOverlay:self.activePolyline level:MKOverlayLevelAboveRoads];

        NSMutableArray *toRemove = [NSMutableArray array];
        for (id<MKAnnotation> ann in self.mapView.annotations) {
            if (![ann isKindOfClass:[MKUserLocation class]]) [toRemove addObject:ann];
        }
        [self.mapView removeAnnotations:toRemove];
        MKPointAnnotation *pin = [[MKPointAnnotation alloc] init];
        pin.coordinate = dest;
        pin.title = name;
        [self.mapView addAnnotation:pin];

        [self.mapView setVisibleMapRect:chosen.polyline.boundingMapRect
                            edgePadding:UIEdgeInsetsMake(185, 45, 220, 45)
                               animated:YES];

        self.previewTitleLbl.text = name;
        NSString *badge = (self.transportMode == MNTransportMotorbike) ? @" • Né cao tốc" : @"";
        self.previewMetaLbl.text = [NSString stringWithFormat:@"%@  •  %@%@", MNFormatETA(self.totalTime), MNFormatDistance(self.totalDistance), badge];
        self.previewCard.hidden = NO;

        if (autoStart) {
            [self startRealNavigation];
        }
    }];
}

- (void)startRealNavigation {
    if (self.steps.count == 0) return;
    [self.simTimer invalidate];
    self.simTimer = nil;
    self.isSimulating = NO;
    self.isNavigating = YES;
    self.currentStepIdx = (self.steps.count > 1 && self.steps[0].distance < 25.0) ? 1 : 0;
    self.announcedPrep = NO;
    self.announcedNow = NO;
    self.offRouteStrikes = 0;

    self.locManager.allowsBackgroundLocationUpdates = YES;
    self.locManager.pausesLocationUpdatesAutomatically = NO;
    [self.locManager startUpdatingLocation];

    self.searchPanel.hidden = YES;
    self.suggestTable.hidden = YES;
    self.previewCard.hidden = YES;
    self.navTopHUD.hidden = NO;
    self.navBottomBar.hidden = NO;
    self.speedLbl.hidden = NO;

    MNNavStep *st = self.steps[self.currentStepIdx];
    [self refreshHUDWithStep:st dist:st.distance remainDist:self.totalDistance remainTime:self.totalTime];

    NSString *sum = [NSString stringWithFormat:@"Còn %@ • %@", MNFormatDistance(self.totalDistance), MNFormatETA(self.totalTime)];
    [[MNNotificationManager shared] pushStep:st distance:st.distance summary:sum urgent:NO force:YES];
    [[MNNotificationManager shared] speak:[NSString stringWithFormat:@"Bắt đầu dẫn đường đến %@. %@", self.destName, st.instruction]];
}

- (void)startSimulation {
    if (!self.activePolyline || self.steps.count == 0) return;
    [self startRealNavigation];
    self.isSimulating = YES;
    self.locManager.allowsBackgroundLocationUpdates = NO;

    NSUInteger count = self.activePolyline.pointCount;
    CLLocationCoordinate2D *pts = malloc(sizeof(CLLocationCoordinate2D) * count);
    [self.activePolyline getCoordinates:pts range:NSMakeRange(0, count)];
    NSMutableArray<CLLocation *> *dense = [NSMutableArray array];
    for (NSUInteger i = 0; i + 1 < count; i++) {
        CLLocation *la = [[CLLocation alloc] initWithLatitude:pts[i].latitude longitude:pts[i].longitude];
        CLLocation *lb = [[CLLocation alloc] initWithLatitude:pts[i+1].latitude longitude:pts[i+1].longitude];
        double d = [la distanceFromLocation:lb];
        NSInteger segs = MAX(1, (NSInteger)ceil(d / 18.0));
        for (NSInteger s = 0; s < segs; s++) {
            double t = (double)s / (double)segs;
            double lat = pts[i].latitude + (pts[i+1].latitude - pts[i].latitude) * t;
            double lng = pts[i].longitude + (pts[i+1].longitude - pts[i].longitude) * t;
            [dense addObject:[[CLLocation alloc] initWithCoordinate:CLLocationCoordinate2DMake(lat, lng) altitude:5 horizontalAccuracy:5 verticalAccuracy:5 course:0 speed:10.0 timestamp:[NSDate date]]];
        }
    }
    free(pts);
    self.simLocations = dense;
    self.simIdx = 0;
    self.simTimer = [NSTimer scheduledTimerWithTimeInterval:0.85 target:self selector:@selector(onSimTick) userInfo:nil repeats:YES];
}

- (void)onSimTick {
    if (!self.isSimulating || self.simIdx >= (NSInteger)self.simLocations.count) {
        [self.simTimer invalidate];
        self.simTimer = nil;
        return;
    }
    CLLocation *loc = self.simLocations[self.simIdx++];
    self.userLocation = loc;
    self.speedLbl.text = @"36\nkm/h";
    [self updateNavigationAtLocation:loc];
}

- (void)stopNavigation {
    [self.simTimer invalidate];
    self.simTimer = nil;
    self.isSimulating = NO;
    self.isNavigating = NO;
    self.locManager.allowsBackgroundLocationUpdates = NO;
    self.locManager.pausesLocationUpdatesAutomatically = YES;
    [[MNNotificationManager shared] stopSpeaking];
    [[MNNotificationManager shared] clearAlerts];

    self.navTopHUD.hidden = YES;
    self.navBottomBar.hidden = YES;
    self.speedLbl.hidden = YES;
    self.searchPanel.hidden = NO;
    self.previewCard.hidden = (self.steps.count == 0);
}

- (void)clearRoute {
    [self stopNavigation];
    self.steps = nil;
    self.destName = nil;
    self.activePolyline = nil;
    [self.mapView removeOverlays:self.mapView.overlays];
    NSMutableArray *toRemove = [NSMutableArray array];
    for (id<MKAnnotation> ann in self.mapView.annotations) {
        if (![ann isKindOfClass:[MKUserLocation class]]) [toRemove addObject:ann];
    }
    [self.mapView removeAnnotations:toRemove];
    self.previewCard.hidden = YES;
}

- (void)refreshHUDWithStep:(MNNavStep *)step dist:(CLLocationDistance)dist remainDist:(CLLocationDistance)remDist remainTime:(NSTimeInterval)remTime {
    self.hudArrowImg.image = [UIImage systemImageNamed:step.sfSymbol];
    self.hudDistLbl.text = self.isSimulating
        ? [NSString stringWithFormat:@"%@ (MÔ PHỎNG)", MNFormatDistance(dist)]
        : MNFormatDistance(dist);
    self.hudStreetLbl.text = step.streetName;

    if (self.currentStepIdx + 1 < (NSInteger)self.steps.count) {
        MNNavStep *nxt = self.steps[self.currentStepIdx + 1];
        self.hudNextLbl.text = [NSString stringWithFormat:@"Tiếp theo: %@ %@", nxt.bandEmoji, nxt.streetName];
    } else {
        self.hudNextLbl.text = @"Sắp tới điểm đích";
    }

    self.navEtaLbl.text = MNFormatETA(remTime);
    self.navRemainLbl.text = [NSString stringWithFormat:@"Còn %@ • Đang đồng bộ Mi Band 9", MNFormatDistance(remDist)];
}

- (void)updateNavigationAtLocation:(CLLocation *)loc {
    if (!self.isNavigating || self.steps.count == 0) return;

    MKMapCamera *cam = [MKMapCamera cameraLookingAtCenterCoordinate:loc.coordinate
                                                       fromDistance:650
                                                              pitch:45
                                                            heading:(loc.course >= 0 ? loc.course : self.mapView.camera.heading)];
    [self.mapView setCamera:cam animated:YES];

    CLLocation *destLoc = [[CLLocation alloc] initWithLatitude:self.destCoord.latitude longitude:self.destCoord.longitude];
    CLLocationDistance distToDest = [loc distanceFromLocation:destLoc];
    if (distToDest <= 28.0) {
        MNNavStep *fin = self.steps.lastObject;
        [[MNNotificationManager shared] pushStep:fin distance:0 summary:nil urgent:YES force:YES];
        [[MNNotificationManager shared] speak:[NSString stringWithFormat:@"Bạn đã đến nơi: %@", self.destName]];
        [self stopNavigation];
        return;
    }

    MNNavStep *step = self.steps[self.currentStepIdx];
    CLLocation *turnLoc = [[CLLocation alloc] initWithLatitude:step.targetCoord.latitude longitude:step.targetCoord.longitude];
    CLLocationDistance distToTurn = [loc distanceFromLocation:turnLoc];

    CLLocationDistance future = 0;
    for (NSInteger i = self.currentStepIdx + 1; i < (NSInteger)self.steps.count; i++) {
        future += self.steps[i].distance;
    }
    CLLocationDistance remDist = distToTurn + future;
    double spd = (loc.speed > 1.5) ? loc.speed : (self.transportMode == MNTransportMotorbike ? 8.5 : 10.5);
    NSTimeInterval remTime = remDist / MAX(4.0, spd);
    NSString *sum = [NSString stringWithFormat:@"Còn %@ • %@", MNFormatDistance(remDist), MNFormatETA(remTime)];

    [self refreshHUDWithStep:step dist:distToTurn remainDist:remDist remainTime:remTime];

    double prepDist = (self.transportMode == MNTransportMotorbike) ? 220.0 : (self.transportMode == MNTransportCar ? 380.0 : 80.0);
    double immDist = (self.transportMode == MNTransportMotorbike) ? 55.0 : (self.transportMode == MNTransportCar ? 90.0 : 25.0);

    if (distToTurn <= 22.0 && self.currentStepIdx + 1 < (NSInteger)self.steps.count) {
        self.currentStepIdx++;
        self.announcedPrep = NO;
        self.announcedNow = NO;
        MNNavStep *nextSt = self.steps[self.currentStepIdx];
        CLLocation *nl = [[CLLocation alloc] initWithLatitude:nextSt.targetCoord.latitude longitude:nextSt.targetCoord.longitude];
        CLLocationDistance nd = [loc distanceFromLocation:nl];
        if (nd > prepDist + 30.0) {
            [[MNNotificationManager shared] pushStep:nextSt distance:nd summary:sum urgent:NO force:NO];
        }
        return;
    }

    if (!self.announcedPrep && distToTurn <= prepDist && distToTurn > immDist) {
        self.announcedPrep = YES;
        [[MNNotificationManager shared] pushStep:step distance:distToTurn summary:sum urgent:NO force:NO];
        [[MNNotificationManager shared] speak:[NSString stringWithFormat:@"Còn %@ nữa, %@", MNFormatDistance(distToTurn), step.instruction]];
    }

    if (!self.announcedNow && distToTurn <= immDist) {
        self.announcedNow = YES;
        [[MNNotificationManager shared] pushStep:step distance:distToTurn summary:nil urgent:YES force:YES];
        [[MNNotificationManager shared] speak:step.instruction];
    }
}

// ============================================================================
// CLLocationManager & MKMapView Delegates
// ============================================================================
- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations {
    CLLocation *latest = locations.lastObject;
    if (!latest || latest.horizontalAccuracy < 0 || latest.horizontalAccuracy > 70) return;
    if (self.isSimulating) return;

    BOOL firstFix = (self.userLocation == nil);
    self.userLocation = latest;
    self.completer.region = MKCoordinateRegionMakeWithDistance(latest.coordinate, 35000, 35000);

    if (firstFix && !self.activePolyline) {
        [self.mapView setRegion:MKCoordinateRegionMakeWithDistance(latest.coordinate, 2000, 2000) animated:YES];
    }

    NSInteger kmh = (latest.speed > 0.5) ? (NSInteger)round(latest.speed * 3.6) : 0;
    self.speedLbl.text = [NSString stringWithFormat:@"%ld\nkm/h", (long)kmh];

    if (self.isNavigating) {
        [self updateNavigationAtLocation:latest];
    }
}

- (MKOverlayRenderer *)mapView:(MKMapView *)mapView rendererForOverlay:(id<MKOverlay>)overlay {
    if ([overlay isKindOfClass:[MKPolyline class]]) {
        MKPolylineRenderer *r = [[MKPolylineRenderer alloc] initWithPolyline:(MKPolyline *)overlay];
        r.strokeColor = [self emeraldColor];
        r.lineWidth = 7.0;
        r.lineCap = kCGLineCapRound;
        r.lineJoin = kCGLineJoinRound;
        return r;
    }
    return [[MKOverlayRenderer alloc] initWithOverlay:overlay];
}

// ============================================================================
// Controls & Mi Band 9 Setup Dialog
// ============================================================================
- (void)toggleVoice {
    MNNotificationManager *m = [MNNotificationManager shared];
    m.voiceMuted = !m.voiceMuted;
    NSString *ic = m.voiceMuted ? @"speaker.slash.fill" : @"speaker.wave.2.fill";
    [self.voiceBtn setImage:[UIImage systemImageNamed:ic] forState:UIControlStateNormal];
    self.voiceBtn.tintColor = m.voiceMuted ? [UIColor secondaryLabelColor] : [self emeraldColor];
}

- (void)recenterMap {
    if (self.userLocation) {
        [self.mapView setRegion:MKCoordinateRegionMakeWithDistance(self.userLocation.coordinate, 1500, 1500) animated:YES];
    }
}

- (void)openMiBandHelp {
    NSInteger curStyle = [[NSUserDefaults standardUserDefaults] integerForKey:@"minavi.arrow_style"];
    NSArray<NSString *> *styleNames = @[@"Khổng lồ 3 dòng (To nhất)", @"Cụm 3 mũi tên màu (⬅️⬅️⬅️)", @"Tiêu chuẩn gọn"];
    NSString *curStyleName = styleNames[(curStyle >= 0 && curStyle < 3) ? curStyle : 0];

    NSString *msg = [NSString stringWithFormat:
        @"Kiểu mũi tên hiện tại: %@\n\n"
        @"1️⃣ Mở Mi Fitness (hoặc Huawei Health) → Thiết bị → Thông báo ứng dụng → BẬT mục 'Khác (Other)'.\n"
        @"2️⃣ Cài đặt iPhone → MiNavi → Vị trí → chọn 'Luôn luôn'.\n"
        @"3️⃣ Trong Google Maps bấm 'Chia sẻ chỉ đường' → chạm 'MiNavi Chỉ đường'!", curStyleName];

    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Thiết lập Đồng hồ & Cỡ mũi tên"
                                                                message:msg
                                                         preferredStyle:UIAlertControllerStyleActionSheet];
    [ac addAction:[UIAlertAction actionWithTitle:@"🔔 Rung thử mũi tên lên đồng hồ (sau 2 giây)" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [[MNNotificationManager shared] requestPermission];
        NSInteger st = [[NSUserDefaults standardUserDefaults] integerForKey:@"minavi.arrow_style"];
        NSString *t = @"⬅️⬅️ 40M • RẼ TRÁI";
        NSString *b = @"　 ／\n◀━━━━\n　 ＼\nĐ. Lê Lợi";
        if (st == 1) {
            t = @"⬅️⬅️⬅️  40M";
            b = @"RẼ TRÁI NGAY\nĐ. Lê Lợi\nCòn 1.8 km • 5 phút";
        } else if (st == 2) {
            t = @"⬅️ RẼ TRÁI (40M)";
            b = @"Đ. Lê Lợi\nCòn 1.8 km • 5 phút";
        }
        [[MNNotificationManager shared] pushRawTitle:t body:b delay:2.0];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"⬆️ Kiểu 1: Mũi tên Khổng lồ 3 dòng (Khuyên dùng)" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [[NSUserDefaults standardUserDefaults] setInteger:0 forKey:@"minavi.arrow_style"];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"⬅️⬅️⬅️ Kiểu 2: Cụm 3 mũi tên màu đậm" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [[NSUserDefaults standardUserDefaults] setInteger:1 forKey:@"minavi.arrow_style"];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"⬅️ Kiểu 3: Gọn nhẹ tiêu chuẩn" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [[NSUserDefaults standardUserDefaults] setInteger:2 forKey:@"minavi.arrow_style"];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"⚙️ Mở Cài đặt quyền iPhone" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSURL *u = [NSURL URLWithString:UIApplicationOpenSettingsURLString];
        if (u) [[UIApplication sharedApplication] openURL:u options:@{} completionHandler:nil];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];
    ac.popoverPresentationController.sourceView = self.view;
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)showAlert:(NSString *)title message:(NSString *)msg {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:msg preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

@end

// ============================================================================
// App Delegate & Entry Point (Supports minavi://share?payload=... from Google Maps)
// ============================================================================
@interface MNAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) MNMainViewController *mainVC;
@end

@implementation MNAppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    [MNNotificationManager shared];
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.mainVC = [[MNMainViewController alloc] init];
    self.window.rootViewController = self.mainVC;
    [self.window makeKeyAndVisible];
    return YES;
}

- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary<UIApplicationOpenURLOptionsKey,id> *)options {
    if (!url) return NO;
    if ([url.scheme.lowercaseString isEqualToString:@"minavi"]) {
        NSURLComponents *comps = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
        NSString *payload = nil;
        BOOL autoStart = YES;
        for (NSURLQueryItem *qi in comps.queryItems) {
            if ([qi.name isEqualToString:@"payload"] || [qi.name isEqualToString:@"q"]) payload = qi.value;
            if ([qi.name isEqualToString:@"autostart"]) autoStart = [qi.value isEqualToString:@"1"];
        }
        if (payload.length > 0) {
            [self.mainVC handleIncomingShareText:payload autoStart:autoStart];
            return YES;
        }
    } else {
        [self.mainVC handleIncomingShareText:url.absoluteString autoStart:YES];
        return YES;
    }
    return NO;
}

@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([MNAppDelegate class]));
    }
}
