#import "MNRouting.h"
#import <math.h>

CLLocationDirection MNBearingDegrees(CLLocationCoordinate2D fromCoord, CLLocationCoordinate2D toCoord) {
    double lat1 = fromCoord.latitude * M_PI / 180.0;
    double lat2 = toCoord.latitude * M_PI / 180.0;
    double dLng = (toCoord.longitude - fromCoord.longitude) * M_PI / 180.0;
    double y = sin(dLng) * cos(lat2);
    double x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLng);
    double rad = atan2(y, x);
    double deg = fmod(rad * 180.0 / M_PI + 360.0, 360.0);
    return deg;
}

@implementation MNResolvedShare
@end

// ============================================================================
// MNCalculatedRoute: Exact Polyline Cumulative Distance, Snap-to-Road & Bearing
// ============================================================================
@implementation MNCalculatedRoute

- (void)projectLocation:(CLLocation *)location
         nearVertexHint:(NSInteger)hintVertex
      outProgressMeters:(CLLocationDistance *)outProgress
      outOffRouteMeters:(CLLocationDistance *)outOffRoute
          outBestVertex:(NSInteger *)outBestVertex
        outSnappedCoord:(CLLocationCoordinate2D *)outSnappedCoord
         outRoadBearing:(CLLocationDirection *)outRoadBearing {
    NSInteger n = (NSInteger)self.allCoords.count;
    if (n == 0 || !location) {
        if (outProgress) *outProgress = 0;
        if (outOffRoute) *outOffRoute = 0;
        if (outBestVertex) *outBestVertex = 0;
        if (outSnappedCoord && location) *outSnappedCoord = location.coordinate;
        if (outRoadBearing) *outRoadBearing = 0;
        return;
    }
    if (n == 1) {
        if (outProgress) *outProgress = 0;
        if (outOffRoute) *outOffRoute = [location distanceFromLocation:self.allCoords[0]];
        if (outBestVertex) *outBestVertex = 0;
        if (outSnappedCoord) *outSnappedCoord = self.allCoords[0].coordinate;
        if (outRoadBearing) *outRoadBearing = 0;
        return;
    }

    CLLocationCoordinate2D p = location.coordinate;
    __block double bestOff = DBL_MAX;
    __block double bestProg = 0;
    __block NSInteger bestIdx = 0;
    __block CLLocationCoordinate2D bestSnap = self.allCoords[0].coordinate;
    __block CLLocationDirection bestBearing = 0;

    // First scan a focused window around hintVertex (prevents jumping across overlapping loops/U-turns!)
    NSInteger winStart = MAX(0, hintVertex - 12);
    NSInteger winEnd = MIN(n - 2, hintVertex + 60);
    if (hintVertex <= 0 || hintVertex >= n) {
        winStart = 0;
        winEnd = n - 2;
    }

    void (^scanRange)(NSInteger, NSInteger) = ^(NSInteger s, NSInteger e) {
        for (NSInteger i = s; i <= e; i++) {
            CLLocation *locA = self.allCoords[i];
            CLLocation *locB = self.allCoords[i + 1];
            double ax = locA.coordinate.longitude, ay = locA.coordinate.latitude;
            double bx = locB.coordinate.longitude, by = locB.coordinate.latitude;
            double dx = bx - ax, dy = by - ay;
            double lenSq = dx * dx + dy * dy;
            double t = 0.0;
            if (lenSq > 1e-14) {
                t = ((p.longitude - ax) * dx + (p.latitude - ay) * dy) / lenSq;
                if (t < 0.0) t = 0.0;
                if (t > 1.0) t = 1.0;
            }
            CLLocationCoordinate2D snapC = CLLocationCoordinate2DMake(ay + t * dy, ax + t * dx);
            CLLocation *proj = [[CLLocation alloc] initWithLatitude:snapC.latitude longitude:snapC.longitude];
            double off = [location distanceFromLocation:proj];
            if (off < bestOff) {
                bestOff = off;
                bestIdx = i;
                bestSnap = snapC;
                double segLen = [self.cumDistances[i + 1] doubleValue] - [self.cumDistances[i] doubleValue];
                bestProg = [self.cumDistances[i] doubleValue] + t * segLen;
                if (lenSq > 1e-12) {
                    bestBearing = MNBearingDegrees(locA.coordinate, locB.coordinate);
                }
            }
        }
    };

    scanRange(winStart, winEnd);
    // If far from local window (e.g. skipped ahead or resumed mid-trip), do full route scan
    if (bestOff > 45.0 && (winStart > 0 || winEnd < n - 2)) {
        scanRange(0, n - 2);
    }

    if (outProgress) *outProgress = bestProg;
    if (outOffRoute) *outOffRoute = bestOff;
    if (outBestVertex) *outBestVertex = bestIdx;
    if (outSnappedCoord) *outSnappedCoord = bestSnap;
    if (outRoadBearing) *outRoadBearing = bestBearing;
}

- (BOOL)coordinateAtDistanceMeters:(CLLocationDistance)meters
                          outCoord:(CLLocationCoordinate2D *)outCoord
                        outBearing:(CLLocationDirection *)outBearing {
    NSInteger n = (NSInteger)self.allCoords.count;
    if (n < 2 || self.cumDistances.count != (NSUInteger)n) return NO;
    double target = MAX(0.0, MIN(meters, self.totalDistance));

    for (NSInteger i = 0; i < n - 1; i++) {
        double d0 = [self.cumDistances[i] doubleValue];
        double d1 = [self.cumDistances[i + 1] doubleValue];
        if (target <= d1 || i == n - 2) {
            double segLen = MAX(0.0001, d1 - d0);
            double t = MAX(0.0, MIN(1.0, (target - d0) / segLen));
            CLLocationCoordinate2D a = self.allCoords[i].coordinate;
            CLLocationCoordinate2D b = self.allCoords[i + 1].coordinate;
            if (outCoord) {
                *outCoord = CLLocationCoordinate2DMake(a.latitude + (b.latitude - a.latitude) * t,
                                                       a.longitude + (b.longitude - a.longitude) * t);
            }
            if (outBearing) {
                // Find next non-tiny segment if a and b are identical
                NSInteger look = i + 1;
                while (look < n - 1 && [self.allCoords[i] distanceFromLocation:self.allCoords[look]] < 1.0) {
                    look++;
                }
                *outBearing = MNBearingDegrees(a, self.allCoords[look].coordinate);
            }
            return YES;
        }
    }
    return NO;
}

@end

// ============================================================================
// Polyline & Helper Utilities
// ============================================================================
static NSArray<CLLocation *> *MNDecodeEncodedPolyline(NSString *encoded, double precision) {
    if (encoded.length == 0) return @[];
    const char *bytes = [encoded UTF8String];
    NSUInteger len = strlen(bytes);
    NSUInteger idx = 0;
    NSInteger lat = 0, lng = 0;
    NSMutableArray<CLLocation *> *coords = [NSMutableArray array];

    while (idx < len) {
        NSInteger b = 0, shift = 0, result = 0;
        do {
            b = bytes[idx++] - 63;
            result |= (b & 0x1F) << shift;
            shift += 5;
        } while (b >= 0x20 && idx < len);
        NSInteger dlat = ((result & 1) ? ~(result >> 1) : (result >> 1));
        lat += dlat;

        if (idx >= len) break;
        shift = 0; result = 0;
        do {
            b = bytes[idx++] - 63;
            result |= (b & 0x1F) << shift;
            shift += 5;
        } while (b >= 0x20 && idx < len);
        NSInteger dlng = ((result & 1) ? ~(result >> 1) : (result >> 1));
        lng += dlng;

        [coords addObject:[[CLLocation alloc] initWithLatitude:(lat / precision) longitude:(lng / precision)]];
    }
    return coords;
}

static MKPolyline *MNMakeMKPolyline(NSArray<CLLocation *> *locs) {
    NSUInteger n = locs.count;
    if (n == 0) return nil;
    CLLocationCoordinate2D *buf = malloc(sizeof(CLLocationCoordinate2D) * n);
    for (NSUInteger i = 0; i < n; i++) buf[i] = locs[i].coordinate;
    MKPolyline *poly = [MKPolyline polylineWithCoordinates:buf count:n];
    free(buf);
    return poly;
}

static NSArray<NSNumber *> *MNBuildCumDistances(NSArray<CLLocation *> *locs) {
    NSMutableArray<NSNumber *> *cum = [NSMutableArray arrayWithCapacity:locs.count];
    double acc = 0.0;
    for (NSUInteger i = 0; i < locs.count; i++) {
        if (i > 0) acc += [locs[i] distanceFromLocation:locs[i - 1]];
        [cum addObject:@(acc)];
    }
    return cum;
}

static NSInteger MNFindNearestVertexForward(NSArray<CLLocation *> *locs, CLLocation *target, NSInteger minIdx) {
    if (locs.count == 0) return 0;
    NSInteger best = MAX(0, MIN(minIdx, (NSInteger)locs.count - 1));
    double bestDist = DBL_MAX;
    for (NSInteger i = best; i < (NSInteger)locs.count; i++) {
        double d = [locs[i] distanceFromLocation:target];
        if (d < bestDist) {
            bestDist = d;
            best = i;
        }
        // Early stop once we found an exact vertex (< 12m) and start moving away
        if (bestDist < 12.0 && d > bestDist + 35.0) break;
    }
    return best;
}

static NSString *MNExtractStreetFromInstruction(NSString *instruction) {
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

// ============================================================================
// Geometric Polyline Turn-Angle Verifier (Eliminates Left/Right Mix-ups & Noise!)
// ============================================================================
static double MNSignedAngleDelta(double bBefore, double bAfter) {
    return fmod(bAfter - bBefore + 540.0, 360.0) - 180.0;
}

static double MNPolylineTurnAngleAtVertex(NSArray<CLLocation *> *coords, NSArray<NSNumber *> *cum, NSInteger vIdx) {
    NSInteger n = (NSInteger)coords.count;
    if (n < 3 || vIdx <= 0 || vIdx >= n - 1) return 0.0;

    double vDist = [cum[vIdx] doubleValue];
    NSInteger bIdx = vIdx;
    while (bIdx > 0 && (vDist - [cum[bIdx] doubleValue]) < 18.0) {
        bIdx--;
    }
    NSInteger aIdx = vIdx;
    while (aIdx < n - 1 && ([cum[aIdx] doubleValue] - vDist) < 18.0) {
        aIdx++;
    }
    if (bIdx == vIdx || aIdx == vIdx) return 0.0;

    double inB = MNBearingDegrees(coords[bIdx].coordinate, coords[vIdx].coordinate);
    double outB = MNBearingDegrees(coords[vIdx].coordinate, coords[aIdx].coordinate);
    return MNSignedAngleDelta(inB, outB);
}

static NSArray<MNManeuver *> *MNVerifyAndFilterManeuvers(NSArray<MNManeuver *> *rawMans,
                                                         NSArray<CLLocation *> *coords,
                                                         NSArray<NSNumber *> *cum) {
    NSMutableArray<MNManeuver *> *clean = [NSMutableArray array];
    for (MNManeuver *m in rawMans) {
        if (m.isArrival) {
            m.index = (NSInteger)clean.count;
            [clean addObject:m];
            continue;
        }
        if (m.isRoundabout) {
            m.index = (NSInteger)clean.count;
            [clean addObject:m];
            continue;
        }

        double geoDelta = MNPolylineTurnAngleAtVertex(coords, cum, m.vertexIndex);
        BOOL isStraightOrSlight = ([m.bandEmoji isEqualToString:@"⬆️"] ||
                                   [m.bandEmoji isEqualToString:@"↖️"] ||
                                   [m.bandEmoji isEqualToString:@"↗️"]);

        // 1. Filter straight/slight road curves (< 22 deg) so watch stays silent on straight roads!
        if (fabs(geoDelta) < 22.0 && isStraightOrSlight) {
            continue;
        }

        // 2. Geometric Left/Right Cross-Check: actual road polyline angle ALWAYS overrides wrong text!
        NSString *stName = (m.streetName.length > 0) ? m.streetName : @"đường phía trước";
        BOOL looksLeft = ([m.bandEmoji isEqualToString:@"⬅️"] || [m.bandEmoji isEqualToString:@"↖️"] || [m.bandEmoji isEqualToString:@"↙️"]);
        BOOL looksRight = ([m.bandEmoji isEqualToString:@"➡️"] || [m.bandEmoji isEqualToString:@"↗️"] || [m.bandEmoji isEqualToString:@"↘️"]);
        BOOL looksStraight = [m.bandEmoji isEqualToString:@"⬆️"];

        if (fabs(geoDelta) >= 145.0) {
            m.bandEmoji = @"↩️";
            m.sfSymbol = @"arrow.uturn.down";
            m.shortAction = @"Quay đầu";
            m.instruction = [NSString stringWithFormat:@"Quay đầu xe tại %@", stName];
        } else if (geoDelta <= -32.0 && (looksRight || looksStraight)) {
            m.bandEmoji = @"⬅️";
            m.sfSymbol = @"arrow.turn.up.left";
            m.shortAction = @"Rẽ trái";
            m.instruction = [NSString stringWithFormat:@"Rẽ trái vào %@", stName];
        } else if (geoDelta >= 32.0 && (looksLeft || looksStraight)) {
            m.bandEmoji = @"➡️";
            m.sfSymbol = @"arrow.turn.up.right";
            m.shortAction = @"Rẽ phải";
            m.instruction = [NSString stringWithFormat:@"Rẽ phải vào %@", stName];
        } else if (geoDelta <= -22.0 && (looksRight || looksStraight)) {
            m.bandEmoji = @"↖️";
            m.sfSymbol = @"arrow.up.left";
            m.shortAction = @"Chếch trái";
            m.instruction = [NSString stringWithFormat:@"Đi chếch sang trái vào %@", stName];
        } else if (geoDelta >= 22.0 && (looksLeft || looksStraight)) {
            m.bandEmoji = @"↗️";
            m.sfSymbol = @"arrow.up.right";
            m.shortAction = @"Chếch phải";
            m.instruction = [NSString stringWithFormat:@"Đi chếch sang phải vào %@", stName];
        }

        // Drop residual straight maneuvers after geometry check
        if ([m.bandEmoji isEqualToString:@"⬆️"]) {
            continue;
        }

        // 3. Deduplicate noisy double-maneuvers < 15m apart
        MNManeuver *prev = clean.lastObject;
        if (prev && !prev.isArrival && !prev.isRoundabout && fabs(m.distanceFromStart - prev.distanceFromStart) < 15.0) {
            continue;
        }

        m.index = (NSInteger)clean.count;
        [clean addObject:m];
    }
    return clean;
}

// ============================================================================
// MNRoutingService Implementation
// ============================================================================
@implementation MNRoutingService

#pragma mark - 1. Google Maps Shared Route & Link Resolver (With Waypoints!)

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

+ (NSArray<CLLocation *> *)extractAllDirDataCoords:(NSString *)urlStr {
    NSMutableArray<CLLocation *> *out = [NSMutableArray array];
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"!1d(-?\\d{1,3}\\.\\d+)!2d(-?\\d{1,2}\\.\\d+)" options:0 error:nil];
    if (!re) return out;
    for (NSTextCheckingResult *m in [re matchesInString:urlStr options:0 range:NSMakeRange(0, urlStr.length)]) {
        if (m.numberOfRanges >= 3) {
            double lng = [[urlStr substringWithRange:[m rangeAtIndex:1]] doubleValue];
            double lat = [[urlStr substringWithRange:[m rangeAtIndex:2]] doubleValue];
            if (fabs(lat) <= 90.0 && fabs(lng) <= 180.0) {
                [out addObject:[[CLLocation alloc] initWithLatitude:lat longitude:lng]];
            }
        }
    }
    return out;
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
          waypoints:(NSArray<CLLocation *> *)waypoints
      overrideTitle:(NSString *)overrideTitle
         completion:(void (^)(MNResolvedShare *, NSError *))completion {
    MKLocalSearchRequest *req = [[MKLocalSearchRequest alloc] init];
    req.naturalLanguageQuery = query;
    if (hasCenter) {
        req.region = MKCoordinateRegionMakeWithDistance(center, 35000, 35000);
    }
    [[[MKLocalSearch alloc] initWithRequest:req] startWithCompletionHandler:^(MKLocalSearchResponse *resp, NSError *err) {
        MKMapItem *first = resp.mapItems.firstObject;
        if (!first) {
            NSError *e = err ?: [NSError errorWithDomain:@"SEAFNavi" code:404 userInfo:@{NSLocalizedDescriptionKey: @"Không tìm thấy địa điểm này trên bản đồ."}];
            completion(nil, e);
            return;
        }
        MNResolvedShare *res = [[MNResolvedShare alloc] init];
        res.destinationName = overrideTitle.length > 0 ? overrideTitle : (first.name ?: query);
        res.destinationCoord = first.placemark.coordinate;
        res.waypoints = waypoints ?: @[];
        res.modeHint = modeHint;
        completion(res, nil);
    }];
}

+ (void)resolveExpandedURL:(NSString *)urlStr
             fallbackTitle:(NSString *)fallbackTitle
                nearCenter:(CLLocationCoordinate2D)center
                 hasCenter:(BOOL)hasCenter
                completion:(void (^)(MNResolvedShare *, NSError *))completion {
    NSString *low = urlStr.lowercaseString;
    NSNumber *modeHint = nil;
    if ([low containsString:@"!3e9"] || [low containsString:@"travelmode=two-wheeler"] || [low containsString:@"travelmode=motorcycle"]) {
        modeHint = @(MNTransportMotorbike);
    } else if ([low containsString:@"!3e0"] || [low containsString:@"travelmode=driving"]) {
        modeHint = @(MNTransportCar);
    }

    BOOL isDir = [low containsString:@"/maps/dir"] || [low containsString:@"daddr="] || [low containsString:@"destination="];
    NSURLComponents *comps = [NSURLComponents componentsWithString:urlStr];

    if (isDir) {
        // Extract intermediate waypoints if Google Maps link has > 2 stops (!1d!2d pairs: 0=Origin, 1..k-2=Intermediates, k-1=Dest)
        NSArray<CLLocation *> *allDirCoords = [self extractAllDirDataCoords:urlStr];
        NSMutableArray<CLLocation *> *intermediates = [NSMutableArray array];
        if (allDirCoords.count >= 3) {
            for (NSUInteger i = 1; i + 1 < allDirCoords.count; i++) {
                [intermediates addObject:allDirCoords[i]];
            }
        }

        for (NSURLQueryItem *qi in comps.queryItems) {
            NSString *k = qi.name.lowercaseString;
            if (([k isEqualToString:@"destination"] || [k isEqualToString:@"daddr"]) && qi.value.length > 0) {
                NSString *v = [qi.value stringByReplacingOccurrencesOfString:@"+" withString:@" "];
                CLLocationCoordinate2D c;
                if ([self matchLatLng:@"^\\s*\\(?(-?\\d{1,2}\\.\\d+)\\s*,\\s*(-?\\d{1,3}\\.\\d+)\\)?\\s*$" inText:v latIdx:1 lngIdx:2 lastMatch:NO outCoord:&c]) {
                    MNResolvedShare *res = [[MNResolvedShare alloc] init];
                    res.destinationName = fallbackTitle ?: @"Điểm đến Google Maps";
                    res.destinationCoord = c;
                    res.waypoints = intermediates;
                    res.modeHint = modeHint;
                    completion(res, nil);
                    return;
                }
                [self searchPlace:v nearCenter:center hasCenter:hasCenter modeNumber:modeHint waypoints:intermediates overrideTitle:fallbackTitle completion:completion];
                return;
            }
        }

        NSString *seg = [self lastDirSegment:urlStr];
        CLLocationCoordinate2D segCoord;
        BOOL segIsCoord = seg && [self matchLatLng:@"^\\s*\\(?(-?\\d{1,2}\\.\\d+)\\s*,\\s*(-?\\d{1,3}\\.\\d+)\\)?\\s*$" inText:seg latIdx:1 lngIdx:2 lastMatch:NO outCoord:&segCoord];
        NSString *bestTitle = (!segIsCoord && seg.length > 0) ? [self cleanTitle:seg] : (fallbackTitle ?: @"Điểm đến Google Maps");

        if (allDirCoords.count > 0) {
            MNResolvedShare *res = [[MNResolvedShare alloc] init];
            res.destinationName = bestTitle;
            res.destinationCoord = allDirCoords.lastObject.coordinate;
            res.waypoints = intermediates;
            res.modeHint = modeHint;
            completion(res, nil);
            return;
        }
        CLLocationCoordinate2D pinCoord;
        if ([self matchLatLng:@"!3d(-?\\d{1,2}\\.\\d+)!4d(-?\\d{1,3}\\.\\d+)" inText:urlStr latIdx:1 lngIdx:2 lastMatch:YES outCoord:&pinCoord]) {
            MNResolvedShare *res = [[MNResolvedShare alloc] init];
            res.destinationName = bestTitle;
            res.destinationCoord = pinCoord;
            res.waypoints = intermediates;
            res.modeHint = modeHint;
            completion(res, nil);
            return;
        }
        if (segIsCoord) {
            MNResolvedShare *res = [[MNResolvedShare alloc] init];
            res.destinationName = fallbackTitle ?: @"Điểm đến Google Maps";
            res.destinationCoord = segCoord;
            res.waypoints = intermediates;
            res.modeHint = modeHint;
            completion(res, nil);
            return;
        }
        if (seg.length > 0) {
            [self searchPlace:[self cleanTitle:seg] nearCenter:center hasCenter:hasCenter modeNumber:modeHint waypoints:intermediates overrideTitle:fallbackTitle completion:completion];
            return;
        }
    }

    // Place URL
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
        MNResolvedShare *res = [[MNResolvedShare alloc] init];
        res.destinationName = pName ?: @"Địa điểm Google Maps";
        res.destinationCoord = placeCoord;
        res.waypoints = @[];
        res.modeHint = modeHint;
        completion(res, nil);
        return;
    }

    for (NSURLQueryItem *qi in comps.queryItems) {
        if (([qi.name isEqualToString:@"q"] || [qi.name isEqualToString:@"query"]) && qi.value.length > 0) {
            [self searchPlace:[self cleanTitle:qi.value] nearCenter:center hasCenter:hasCenter modeNumber:modeHint waypoints:@[] overrideTitle:fallbackTitle completion:completion];
            return;
        }
    }

    if (fallbackTitle.length > 0) {
        [self searchPlace:fallbackTitle nearCenter:center hasCenter:hasCenter modeNumber:modeHint waypoints:@[] overrideTitle:fallbackTitle completion:completion];
    } else {
        NSError *e = [NSError errorWithDomain:@"SEAFNavi" code:400 userInfo:@{NSLocalizedDescriptionKey: @"Không đọc được toạ độ từ đường link chia sẻ."}];
        completion(nil, e);
    }
}

+ (void)resolveSharedText:(NSString *)rawText
               nearCenter:(CLLocationCoordinate2D)center
                hasCenter:(BOOL)hasCenter
               completion:(void (^)(MNResolvedShare *, NSError *))completion {
    NSString *trimmed = [rawText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) {
        NSError *e = [NSError errorWithDomain:@"SEAFNavi" code:400 userInfo:@{NSLocalizedDescriptionKey: @"Nội dung tìm kiếm trống."}];
        completion(nil, e);
        return;
    }

    NSString *hintTitle = [self extractTitleFromShareText:trimmed];
    CLLocationCoordinate2D direct;
    if ([self matchLatLng:@"^\\s*\\(?(-?\\d{1,2}\\.\\d+)\\s*,\\s*(-?\\d{1,3}\\.\\d+)\\)?\\s*$" inText:trimmed latIdx:1 lngIdx:2 lastMatch:NO outCoord:&direct]) {
        MNResolvedShare *res = [[MNResolvedShare alloc] init];
        res.destinationName = hintTitle ?: @"Điểm đã ghim";
        res.destinationCoord = direct;
        res.waypoints = @[];
        completion(res, nil);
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

    [self searchPlace:(hintTitle ?: trimmed) nearCenter:center hasCenter:hasCenter modeNumber:nil waypoints:@[] overrideTitle:nil completion:completion];
}

#pragma mark - 2. Multi-Engine Route Dispatcher (Google Routes TWO_WHEELER -> OSRM -> Apple Maps)

+ (void)calculateRouteFrom:(CLLocationCoordinate2D)origin
                        to:(CLLocationCoordinate2D)destination
           destinationName:(NSString *)destName
                 waypoints:(NSArray<CLLocation *> *)waypoints
                 transport:(MNTransportMode)transport
                completion:(void (^)(MNCalculatedRoute *, NSError *))completion {
    MNSettings *cfg = [MNSettings shared];
    NSString *gKey = [cfg.googleAPIKey stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    // Priority 1: If user provided a Google API Key and Source is Auto -> genuine Google Routes API v2 TWO_WHEELER!
    if (gKey.length >= 20 && cfg.routingSource == MNRoutingSourceAuto) {
        [self calculateWithGoogleRoutesFrom:origin to:destination destinationName:destName waypoints:waypoints transport:transport apiKey:gKey completion:^(MNCalculatedRoute *route, NSError *err) {
            if (route) {
                completion(route, nil);
            } else {
                // Automatic graceful fallback to OSRM -> Apple Maps
                [self calculateWithOSRMFrom:origin to:destination destinationName:destName waypoints:waypoints transport:transport completion:^(MNCalculatedRoute *osrmRoute, NSError *osrmErr) {
                    if (osrmRoute) completion(osrmRoute, nil);
                    else [self calculateWithAppleFrom:origin to:destination destinationName:destName transport:transport completion:completion];
                }];
            }
        }];
        return;
    }

    // Priority 2: OSRM (OpenStreetMap) when Source is Auto or OSRM
    if (cfg.routingSource == MNRoutingSourceAuto || cfg.routingSource == MNRoutingSourceOSRM) {
        [self calculateWithOSRMFrom:origin to:destination destinationName:destName waypoints:waypoints transport:transport completion:^(MNCalculatedRoute *osrmRoute, NSError *osrmErr) {
            if (osrmRoute) {
                completion(osrmRoute, nil);
            } else {
                [self calculateWithAppleFrom:origin to:destination destinationName:destName transport:transport completion:completion];
            }
        }];
        return;
    }

    // Priority 3: Apple Maps (with exact fixed maneuver alignment!)
    [self calculateWithAppleFrom:origin to:destination destinationName:destName transport:transport completion:completion];
}

#pragma mark - 2A. Google Routes API v2 (100% Genuine Google Maps TWO_WHEELER Motorbike!)

+ (void)calculateWithGoogleRoutesFrom:(CLLocationCoordinate2D)origin
                                   to:(CLLocationCoordinate2D)destination
                      destinationName:(NSString *)destName
                            waypoints:(NSArray<CLLocation *> *)waypoints
                            transport:(MNTransportMode)transport
                               apiKey:(NSString *)apiKey
                           completion:(void (^)(MNCalculatedRoute *, NSError *))completion {
    NSURL *url = [NSURL URLWithString:@"https://routes.googleapis.com/directions/v2:computeRoutes"];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:8.0];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setValue:apiKey forHTTPHeaderField:@"X-Goog-Api-Key"];
    [req setValue:@"routes.duration,routes.distanceMeters,routes.polyline.encodedPolyline,routes.legs.steps.navigationInstruction,routes.legs.steps.startLocation,routes.legs.steps.distanceMeters" forHTTPHeaderField:@"X-Goog-FieldMask"];

    NSString *travelMode = (transport == MNTransportMotorbike) ? @"TWO_WHEELER" : @"DRIVE";
    NSMutableDictionary *body = [@{
        @"origin": @{@"location": @{@"latLng": @{@"latitude": @(origin.latitude), @"longitude": @(origin.longitude)}}},
        @"destination": @{@"location": @{@"latLng": @{@"latitude": @(destination.latitude), @"longitude": @(destination.longitude)}}},
        @"travelMode": travelMode,
        @"languageCode": @"vi",
        @"units": @"METRIC"
    } mutableCopy];

    if (transport == MNTransportMotorbike) {
        body[@"routeModifiers"] = @{@"avoidHighways": @YES, @"avoidTolls": @YES};
    }
    if (waypoints.count > 0) {
        NSMutableArray *inters = [NSMutableArray array];
        for (CLLocation *wp in waypoints) {
            [inters addObject:@{@"location": @{@"latLng": @{@"latitude": @(wp.coordinate.latitude), @"longitude": @(wp.coordinate.longitude)}}}];
        }
        body[@"intermediates"] = inters;
    }

    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];

    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        if (err || data.length == 0) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, err); });
            return;
        }
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSArray *routes = json[@"routes"];
        if (![routes isKindOfClass:[NSArray class]] || routes.count == 0) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, [NSError errorWithDomain:@"SEAFNavi" code:500 userInfo:nil]); });
            return;
        }
        NSDictionary *r0 = routes[0];
        NSString *encPoly = [r0[@"polyline"][@"encodedPolyline"] isKindOfClass:[NSString class]] ? r0[@"polyline"][@"encodedPolyline"] : @"";
        NSArray<CLLocation *> *coords = MNDecodeEncodedPolyline(encPoly, 1e5);
        if (coords.count < 2) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, [NSError errorWithDomain:@"SEAFNavi" code:500 userInfo:nil]); });
            return;
        }
        NSArray<NSNumber *> *cum = MNBuildCumDistances(coords);
        double totalDist = [cum.lastObject doubleValue];
        NSString *durStr = [r0[@"duration"] isKindOfClass:[NSString class]] ? r0[@"duration"] : @"";
        double durSec = durStr.length > 0 ? [[durStr stringByReplacingOccurrencesOfString:@"s" withString:@""] doubleValue] : (totalDist / 8.5);

        NSMutableArray<MNManeuver *> *mans = [NSMutableArray array];
        NSInteger cursor = 0;
        NSArray *legs = r0[@"legs"];
        for (NSDictionary *leg in legs) {
            NSArray *steps = leg[@"steps"];
            for (NSUInteger i = 0; i < steps.count; i++) {
                NSDictionary *st = steps[i];
                // Skip step 0 ("Head north...") as a turn maneuver — maneuvers start at step 1!
                if (i == 0 && mans.count == 0) continue;
                NSDictionary *nav = st[@"navigationInstruction"];
                NSString *ins = nav[@"instructions"];
                if (![ins isKindOfClass:[NSString class]] || ins.length == 0) continue;

                NSDictionary *ll = st[@"startLocation"][@"latLng"];
                double slat = [ll[@"latitude"] doubleValue];
                double slng = [ll[@"longitude"] doubleValue];
                CLLocation *sloc = [[CLLocation alloc] initWithLatitude:slat longitude:slng];
                NSInteger vIdx = MNFindNearestVertexForward(coords, sloc, cursor);
                cursor = vIdx;

                MNManeuver *m = [[MNManeuver alloc] init];
                m.index = (NSInteger)mans.count;
                m.instruction = ins;
                m.streetName = MNExtractStreetFromInstruction(ins);
                m.coordinate = coords[vIdx].coordinate;
                m.vertexIndex = vIdx;
                m.distanceFromStart = [cum[vIdx] doubleValue];
                NSString *em, *sym, *act; BOOL arr = NO;
                MNParseManeuverText(ins, NO, &em, &sym, &act, &arr);
                m.bandEmoji = em; m.sfSymbol = sym; m.shortAction = act; m.isArrival = NO;
                m.isRoundabout = [em isEqualToString:@"🔄"];
                [mans addObject:m];
            }
        }

        // Always append exact Arrival maneuver at final vertex
        MNManeuver *arrM = [[MNManeuver alloc] init];
        arrM.index = (NSInteger)mans.count;
        arrM.instruction = [NSString stringWithFormat:@"Đến nơi: %@", destName];
        arrM.streetName = destName;
        arrM.bandEmoji = @"🏁"; arrM.sfSymbol = @"flag.checkered"; arrM.shortAction = @"Đến nơi";
        arrM.coordinate = coords.lastObject.coordinate;
        arrM.vertexIndex = (NSInteger)coords.count - 1;
        arrM.distanceFromStart = totalDist;
        arrM.isArrival = YES;
        [mans addObject:arrM];

        MNCalculatedRoute *out = [[MNCalculatedRoute alloc] init];
        out.allCoords = coords;
        out.cumDistances = cum;
        out.polyline = MNMakeMKPolyline(coords);
        out.maneuvers = MNVerifyAndFilterManeuvers(mans, coords, cum);
        out.totalDistance = totalDist;
        out.expectedTime = MAX(60.0, durSec);
        out.destinationName = destName;
        out.destinationCoord = destination;
        out.engineName = (transport == MNTransportMotorbike) ? @"Google Maps Xe máy" : @"Google Maps";

        dispatch_async(dispatch_get_main_queue(), ^{ completion(out, nil); });
    }] resume];
}

#pragma mark - 2B. OpenStreetMap OSRM Engine (Free, Waypoint-aware, Clean Vietnamese Turns!)

+ (void)parseOSRMManeuverType:(NSString *)type modifier:(NSString *)mod street:(NSString *)street exit:(NSInteger)exitNum
                     outEmoji:(NSString **)outEmoji outSym:(NSString **)outSym outAct:(NSString **)outAct outInst:(NSString **)outInst {
    NSString *t = type.lowercaseString ?: @"";
    NSString *m = mod.lowercaseString ?: @"";
    NSString *st = street.length > 0 ? street : @"đường phía trước";

    if ([t isEqualToString:@"roundabout"] || [t isEqualToString:@"rotary"]) {
        *outEmoji = @"🔄"; *outSym = @"arrow.triangle.2.circlepath"; *outAct = @"Vào vòng xuyến";
        *outInst = exitNum > 0
            ? [NSString stringWithFormat:@"Vào vòng xuyến, ra lối thứ %ld vào %@", (long)exitNum, st]
            : [NSString stringWithFormat:@"Vào vòng xuyến sang %@", st];
        return;
    }
    if ([m isEqualToString:@"uturn"]) {
        *outEmoji = @"↩️"; *outSym = @"arrow.uturn.down"; *outAct = @"Quay đầu";
        *outInst = [NSString stringWithFormat:@"Quay đầu xe tại %@", st]; return;
    }
    if ([m isEqualToString:@"sharp left"]) {
        *outEmoji = @"↙️"; *outSym = @"arrow.down.left"; *outAct = @"Ngoặt trái";
        *outInst = [NSString stringWithFormat:@"Ngoặt gấp sang trái vào %@", st]; return;
    }
    if ([m isEqualToString:@"sharp right"]) {
        *outEmoji = @"↘️"; *outSym = @"arrow.down.right"; *outAct = @"Ngoặt phải";
        *outInst = [NSString stringWithFormat:@"Ngoặt gấp sang phải vào %@", st]; return;
    }
    if ([m isEqualToString:@"slight left"]) {
        *outEmoji = @"↖️"; *outSym = @"arrow.up.left"; *outAct = @"Chếch trái";
        *outInst = [NSString stringWithFormat:@"Đi chếch sang trái vào %@", st]; return;
    }
    if ([m isEqualToString:@"slight right"]) {
        *outEmoji = @"↗️"; *outSym = @"arrow.up.right"; *outAct = @"Chếch phải";
        *outInst = [NSString stringWithFormat:@"Đi chếch sang phải vào %@", st]; return;
    }
    if ([m isEqualToString:@"left"]) {
        *outEmoji = @"⬅️"; *outSym = @"arrow.turn.up.left"; *outAct = @"Rẽ trái";
        *outInst = [NSString stringWithFormat:@"Rẽ trái vào %@", st]; return;
    }
    if ([m isEqualToString:@"right"]) {
        *outEmoji = @"➡️"; *outSym = @"arrow.turn.up.right"; *outAct = @"Rẽ phải";
        *outInst = [NSString stringWithFormat:@"Rẽ phải vào %@", st]; return;
    }
    *outEmoji = @"⬆️"; *outSym = @"arrow.up"; *outAct = @"Đi thẳng";
    *outInst = [NSString stringWithFormat:@"Tiếp tục đi thẳng trên %@", st];
}

+ (BOOL)osrmRouteHasExpressway:(NSDictionary *)routeDict {
    NSArray<NSString *> *bad = @[@"cao tốc", @"đường cao tốc", @"ct0", @"ct1", @"ct2", @"ct.", @"expressway", @"hầm thủ thiêm", @"hầm vượt sông sài gòn"];
    NSArray *legs = [routeDict[@"legs"] isKindOfClass:[NSArray class]] ? routeDict[@"legs"] : @[];
    for (NSDictionary *leg in legs) {
        NSArray *steps = [leg[@"steps"] isKindOfClass:[NSArray class]] ? leg[@"steps"] : @[];
        for (NSDictionary *st in steps) {
            NSString *nm = [st[@"name"] isKindOfClass:[NSString class]] ? [st[@"name"] lowercaseString] : @"";
            for (NSString *kw in bad) {
                if ([nm containsString:kw]) return YES;
            }
        }
    }
    return NO;
}

+ (void)calculateWithOSRMFrom:(CLLocationCoordinate2D)origin
                           to:(CLLocationCoordinate2D)destination
              destinationName:(NSString *)destName
                    waypoints:(NSArray<CLLocation *> *)waypoints
                    transport:(MNTransportMode)transport
                   completion:(void (^)(MNCalculatedRoute *, NSError *))completion {
    NSMutableArray<NSString *> *coordParts = [NSMutableArray array];
    [coordParts addObject:[NSString stringWithFormat:@"%.6f,%.6f", origin.longitude, origin.latitude]];
    for (CLLocation *wp in waypoints) {
        [coordParts addObject:[NSString stringWithFormat:@"%.6f,%.6f", wp.coordinate.longitude, wp.coordinate.latitude]];
    }
    [coordParts addObject:[NSString stringWithFormat:@"%.6f,%.6f", destination.longitude, destination.latitude]];

    // NOTE: Public router.project-osrm.org rejects &exclude=motorway with HTTP 400!
    // Instead request alternatives=true and pick the safest non-expressway route for Motorbike.
    NSString *urlStr = [NSString stringWithFormat:@"https://router.project-osrm.org/route/v1/driving/%@?overview=full&geometries=polyline&steps=true&alternatives=true",
                        [coordParts componentsJoinedByString:@";"]];

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlStr]
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                   timeoutInterval:7.0];
    [req setValue:@"SEAFNavi-iOS/2.2" forHTTPHeaderField:@"User-Agent"];

    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        if (err || data.length == 0) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, err); });
            return;
        }
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![[json[@"code"] description] isEqualToString:@"Ok"]) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, [NSError errorWithDomain:@"SEAFNavi" code:502 userInfo:nil]); });
            return;
        }
        NSArray *routes = json[@"routes"];
        if (![routes isKindOfClass:[NSArray class]] || routes.count == 0) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, [NSError errorWithDomain:@"SEAFNavi" code:404 userInfo:nil]); });
            return;
        }

        NSDictionary *r0 = routes[0];
        if (transport == MNTransportMotorbike) {
            for (NSDictionary *cand in routes) {
                if ([cand isKindOfClass:[NSDictionary class]] && ![self osrmRouteHasExpressway:cand]) {
                    r0 = cand;
                    break;
                }
            }
        }
        NSString *geom = [r0[@"geometry"] isKindOfClass:[NSString class]] ? r0[@"geometry"] : @"";
        NSArray<CLLocation *> *coords = MNDecodeEncodedPolyline(geom, 1e5);
        if (coords.count < 2) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, [NSError errorWithDomain:@"SEAFNavi" code:500 userInfo:nil]); });
            return;
        }
        NSArray<NSNumber *> *cum = MNBuildCumDistances(coords);
        double totalDist = [cum.lastObject doubleValue];
        double durSec = [r0[@"duration"] doubleValue];
        if (transport == MNTransportMotorbike) durSec = MAX(60.0, durSec * 1.05);

        NSMutableArray<MNManeuver *> *mans = [NSMutableArray array];
        NSInteger cursor = 0;

        for (NSDictionary *leg in r0[@"legs"]) {
            if (![leg isKindOfClass:[NSDictionary class]]) continue;
            NSArray *legSteps = leg[@"steps"];
            if (![legSteps isKindOfClass:[NSArray class]]) continue;
            for (NSDictionary *st in legSteps) {
                NSDictionary *man = [st[@"maneuver"] isKindOfClass:[NSDictionary class]] ? st[@"maneuver"] : nil;
                if (!man) continue;
                NSString *mType = [man[@"type"] isKindOfClass:[NSString class]] ? [man[@"type"] lowercaseString] : @"";
                NSString *mMod = [man[@"modifier"] isKindOfClass:[NSString class]] ? [man[@"modifier"] lowercaseString] : @"";
                // Skip depart, arrive, and duplicate exit roundabout (entry already specifies exit number!)
                if ([mType isEqualToString:@"depart"] || [mType isEqualToString:@"arrive"] ||
                    [mType isEqualToString:@"exit roundabout"] || [mType isEqualToString:@"exit rotary"]) {
                    continue;
                }

                NSString *street = [st[@"name"] isKindOfClass:[NSString class]] ? st[@"name"] : @"";
                NSInteger exitNum = [man[@"exit"] isKindOfClass:[NSNumber class]] ? [man[@"exit"] integerValue] : 0;
                NSArray *mloc = man[@"location"]; // [lng, lat]
                if (![mloc isKindOfClass:[NSArray class]] || mloc.count < 2) continue;

                CLLocation *loc = [[CLLocation alloc] initWithLatitude:[mloc[1] doubleValue] longitude:[mloc[0] doubleValue]];
                NSInteger vIdx = MNFindNearestVertexForward(coords, loc, cursor);
                cursor = vIdx;

                if (([mType isEqualToString:@"new name"] || [mType isEqualToString:@"continue"]) &&
                    ([mMod isEqualToString:@"straight"] || mMod.length == 0)) {
                    continue;
                }

                NSString *em, *sym, *act, *inst;
                [self parseOSRMManeuverType:mType modifier:mMod street:street exit:exitNum outEmoji:&em outSym:&sym outAct:&act outInst:&inst];

                MNManeuver *mv = [[MNManeuver alloc] init];
                mv.index = (NSInteger)mans.count;
                mv.instruction = inst;
                mv.streetName = street.length > 0 ? street : act;
                mv.bandEmoji = em; mv.sfSymbol = sym; mv.shortAction = act;
                mv.coordinate = coords[vIdx].coordinate;
                mv.vertexIndex = vIdx;
                mv.distanceFromStart = [cum[vIdx] doubleValue];
                mv.isArrival = NO;
                mv.isRoundabout = ([mType isEqualToString:@"roundabout"] || [mType isEqualToString:@"rotary"]);
                [mans addObject:mv];
            }
        }

        MNManeuver *arrM = [[MNManeuver alloc] init];
        arrM.index = (NSInteger)mans.count;
        arrM.instruction = [NSString stringWithFormat:@"Đến nơi: %@", destName];
        arrM.streetName = destName;
        arrM.bandEmoji = @"🏁"; arrM.sfSymbol = @"flag.checkered"; arrM.shortAction = @"Đến nơi";
        arrM.coordinate = coords.lastObject.coordinate;
        arrM.vertexIndex = (NSInteger)coords.count - 1;
        arrM.distanceFromStart = totalDist;
        arrM.isArrival = YES;
        [mans addObject:arrM];

        MNCalculatedRoute *out = [[MNCalculatedRoute alloc] init];
        out.allCoords = coords;
        out.cumDistances = cum;
        out.polyline = MNMakeMKPolyline(coords);
        out.maneuvers = MNVerifyAndFilterManeuvers(mans, coords, cum);
        out.totalDistance = totalDist;
        out.expectedTime = MAX(60.0, durSec);
        out.destinationName = destName;
        out.destinationCoord = destination;
        out.engineName = (transport == MNTransportMotorbike) ? @"OpenStreetMap (Xe máy)" : @"OpenStreetMap (Ô tô)";

        dispatch_async(dispatch_get_main_queue(), ^{ completion(out, nil); });
    }] resume];
}

#pragma mark - 2C. Apple Maps MKDirections Engine (ZERO Off-By-One Maneuver Fix!)

+ (BOOL)appleRouteHasExpressway:(MKRoute *)route {
    NSArray<NSString *> *bad = @[@"cao tốc", @"đường cao tốc", @"ct0", @"ct1", @"ct2", @"ct.", @"expressway", @"hầm thủ thiêm", @"hầm vượt sông sài gòn"];
    NSString *rn = route.name.lowercaseString ?: @"";
    for (NSString *kw in bad) { if ([rn containsString:kw]) return YES; }
    for (MKRouteStep *st in route.steps) {
        NSString *ins = st.instructions.lowercaseString ?: @"";
        for (NSString *kw in bad) { if ([ins containsString:kw]) return YES; }
    }
    return NO;
}

+ (void)calculateWithAppleFrom:(CLLocationCoordinate2D)origin
                            to:(CLLocationCoordinate2D)destination
               destinationName:(NSString *)destName
                     transport:(MNTransportMode)transport
                    completion:(void (^)(MNCalculatedRoute *, NSError *))completion {
    MKDirectionsRequest *req = [[MKDirectionsRequest alloc] init];
    req.source = [[MKMapItem alloc] initWithPlacemark:[[MKPlacemark alloc] initWithCoordinate:origin]];
    req.destination = [[MKMapItem alloc] initWithPlacemark:[[MKPlacemark alloc] initWithCoordinate:destination]];
    req.requestsAlternateRoutes = YES;

    req.transportType = MKDirectionsTransportTypeAutomobile;
    if (transport == MNTransportMotorbike) {
        if (@available(iOS 16.0, *)) {
            req.highwayPreference = MKDirectionsRoutePreferenceAvoid;
            req.tollPreference = MKDirectionsRoutePreferenceAvoid;
        }
    }

    [[[MKDirections alloc] initWithRequest:req] calculateDirectionsWithCompletionHandler:^(MKDirectionsResponse *resp, NSError *err) {
        if (resp.routes.count == 0) {
            completion(nil, err ?: [NSError errorWithDomain:@"SEAFNavi" code:404 userInfo:@{NSLocalizedDescriptionKey: @"Không tìm thấy đường đi phù hợp."}]);
            return;
        }

        MKRoute *chosen = resp.routes.firstObject;
        BOOL hwWarn = NO;
        if (transport == MNTransportMotorbike) {
            MKRoute *safe = nil;
            for (MKRoute *cand in resp.routes) {
                if (![self appleRouteHasExpressway:cand]) { safe = cand; break; }
            }
            if (safe) chosen = safe;
            else hwWarn = [self appleRouteHasExpressway:chosen];
        }

        // Flatten exact polyline from chosen.polyline
        NSUInteger ptCount = chosen.polyline.pointCount;
        CLLocationCoordinate2D *buf = malloc(sizeof(CLLocationCoordinate2D) * ptCount);
        [chosen.polyline getCoordinates:buf range:NSMakeRange(0, ptCount)];
        NSMutableArray<CLLocation *> *coords = [NSMutableArray arrayWithCapacity:ptCount];
        for (NSUInteger i = 0; i < ptCount; i++) {
            [coords addObject:[[CLLocation alloc] initWithLatitude:buf[i].latitude longitude:buf[i].longitude]];
        }
        free(buf);

        NSArray<NSNumber *> *cum = MNBuildCumDistances(coords);
        double totalDist = [cum.lastObject doubleValue];

        // CRITICAL FIX: In MKRoute.steps, step[k].instructions happens at step[k].polyline[0] (the START of step[k]!),
        // NOT the end of step[k]! So skipping k=0 ("Depart...") aligns every single upcoming turn with 100% precision!
        NSMutableArray<MNManeuver *> *mans = [NSMutableArray array];
        NSInteger cursor = 0;
        NSArray<MKRouteStep *> *steps = chosen.steps;
        for (NSUInteger k = 1; k < steps.count; k++) {
            MKRouteStep *st = steps[k];
            NSString *ins = [st.instructions stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (ins.length == 0) continue;

            CLLocationCoordinate2D startCoord = destination;
            if (st.polyline.pointCount > 0) {
                [st.polyline getCoordinates:&startCoord range:NSMakeRange(0, 1)];
            }
            CLLocation *sloc = [[CLLocation alloc] initWithLatitude:startCoord.latitude longitude:startCoord.longitude];
            NSInteger vIdx = MNFindNearestVertexForward(coords, sloc, cursor);
            cursor = vIdx;

            NSString *em, *sym, *act; BOOL arr = NO;
            MNParseManeuverText(ins, (k == steps.count - 1), &em, &sym, &act, &arr);
            if (arr) continue; // We append unified arrival at final vertex below

            MNManeuver *mv = [[MNManeuver alloc] init];
            mv.index = (NSInteger)mans.count;
            mv.instruction = ins;
            mv.streetName = MNExtractStreetFromInstruction(ins);
            mv.bandEmoji = em; mv.sfSymbol = sym; mv.shortAction = act;
            mv.coordinate = coords[vIdx].coordinate;
            mv.vertexIndex = vIdx;
            mv.distanceFromStart = [cum[vIdx] doubleValue];
            mv.isArrival = NO;
            mv.isRoundabout = [em isEqualToString:@"🔄"];
            [mans addObject:mv];
        }

        MNManeuver *arrM = [[MNManeuver alloc] init];
        arrM.index = (NSInteger)mans.count;
        arrM.instruction = [NSString stringWithFormat:@"Đến nơi: %@", destName];
        arrM.streetName = destName;
        arrM.bandEmoji = @"🏁"; arrM.sfSymbol = @"flag.checkered"; arrM.shortAction = @"Đến nơi";
        arrM.coordinate = coords.lastObject.coordinate;
        arrM.vertexIndex = (NSInteger)coords.count - 1;
        arrM.distanceFromStart = totalDist;
        arrM.isArrival = YES;
        [mans addObject:arrM];

        MNCalculatedRoute *out = [[MNCalculatedRoute alloc] init];
        out.allCoords = coords;
        out.cumDistances = cum;
        out.polyline = chosen.polyline;
        out.maneuvers = MNVerifyAndFilterManeuvers(mans, coords, cum);
        out.totalDistance = totalDist;
        out.expectedTime = (transport == MNTransportMotorbike) ? MAX(60.0, chosen.expectedTravelTime * 0.92) : chosen.expectedTravelTime;
        out.destinationName = destName;
        out.destinationCoord = destination;
        out.engineName = (transport == MNTransportMotorbike) ? @"Apple Maps (Né Cao tốc)" : @"Apple Maps";
        out.hasHighwayWarning = hwWarn;

        completion(out, nil);
    }];
}

@end
