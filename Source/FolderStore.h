#import <Cocoa/Cocoa.h>
#import "Artwork.h"

NSImage *FHImage(uint32_t rgb, NSInteger width);
BOOL FHIsFolder(NSURL *url);
BOOL FHCanRestore(NSURL *url);
// Pass nil as the icon to restore. A non-nil return value describes a failure.
// Call serially. Only NSWorkspace writes Finder icon metadata.
NSString *FHChange(NSURL *url, NSImage *icon);
