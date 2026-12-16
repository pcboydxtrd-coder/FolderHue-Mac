#import <Cocoa/Cocoa.h>
#define FHWidth 736
#define FHHeight 460
#define FHLeft 310
NSColor *FHColor(uint32_t value);
uint32_t FHRGB(NSColor *color);
NSColor *FHPair(NSView *view, uint32_t light, uint32_t dark);
typedef NS_ENUM(NSInteger, FHStyle) {
    FHSwatch, FHPrimary, FHChoose, FHCustom, FHRestore, FHReveal
};
@interface FHButton : NSButton
@property FHStyle style;
@property uint32_t rgb;
@property BOOL selected;
@end

@protocol FHDrop <NSObject>
- (BOOL)acceptFolders:(NSArray<NSURL *> *)urls;
@end
@interface FHCanvas : NSView
@property (weak) id<FHDrop> receiver;
@property uint32_t rgb;
@property BOOL dragOver;
@property BOOL locked;
@property BOOL invalid;
@property BOOL editing;
@end
