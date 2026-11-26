#import "VAAlertPlatform.h"

NSArray<NSValue *> *VAAlertDivisionFramesForView(UIView *view) {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 270100
    if (@available(iOS 27.1, *)) {
        NSMutableArray<NSValue *> *frames = [NSMutableArray array];
        for (UIViewReservedRegion *region in [view reservedRegionsOfKind:UIViewReservedRegionKind.divisionRegionKind]) {
            [frames addObject:[NSValue valueWithCGRect:region.frame]];
        }
        return frames;
    }
#endif
    (void)view;
    return @[];
}
