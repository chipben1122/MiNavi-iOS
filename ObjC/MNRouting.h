#import <Foundation/Foundation.h>
#import <MapKit/MapKit.h>
#import <CoreLocation/CoreLocation.h>
#import "MNSettings.h"

@interface MNResolvedShare : NSObject
@property (nonatomic, copy) NSString *destinationName;
@property (nonatomic, assign) CLLocationCoordinate2D destinationCoord;
@property (nonatomic, strong) NSArray<CLLocation *> *waypoints; // Intermediate waypoints from Google Maps /maps/dir/
@property (nonatomic, strong) NSNumber *modeHint;               // Optional MNTransportMode
@end

@interface MNCalculatedRoute : NSObject
@property (nonatomic, strong) MKPolyline *polyline;
@property (nonatomic, strong) NSArray<CLLocation *> *allCoords;
@property (nonatomic, strong) NSArray<NSNumber *> *cumDistances; // Cumulative meters along polyline
@property (nonatomic, strong) NSArray<MNManeuver *> *maneuvers;  // Ordered upcoming turns + arrival
@property (nonatomic, assign) CLLocationDistance totalDistance;
@property (nonatomic, assign) NSTimeInterval expectedTime;
@property (nonatomic, copy) NSString *destinationName;
@property (nonatomic, assign) CLLocationCoordinate2D destinationCoord;
@property (nonatomic, copy) NSString *engineName;
@property (nonatomic, assign) BOOL hasHighwayWarning;

/// Exact road-following projection onto route polyline (never straight-line crow-flies!)
- (void)projectLocation:(CLLocation *)location
         nearVertexHint:(NSInteger)hintVertex
      outProgressMeters:(CLLocationDistance *)outProgress
      outOffRouteMeters:(CLLocationDistance *)outOffRoute
          outBestVertex:(NSInteger *)outBestVertex;
@end

@interface MNRoutingService : NSObject

+ (void)resolveSharedText:(NSString *)rawText
               nearCenter:(CLLocationCoordinate2D)center
                hasCenter:(BOOL)hasCenter
               completion:(void (^)(MNResolvedShare *resolved, NSError *error))completion;

+ (void)calculateRouteFrom:(CLLocationCoordinate2D)origin
                        to:(CLLocationCoordinate2D)destination
           destinationName:(NSString *)destName
                 waypoints:(NSArray<CLLocation *> *)waypoints
                 transport:(MNTransportMode)transport
                completion:(void (^)(MNCalculatedRoute *route, NSError *error))completion;

@end
