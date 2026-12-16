#import "Controls.h"
#import <math.h>
NSColor *FHColor(uint32_t v) {
    return [NSColor colorWithSRGBRed:((v>>16)&255)/255.0 green:((v>>8)&255)/255.0 blue:(v&255)/255.0 alpha:1];
}
static uint32_t byteValue(CGFloat v) {return (uint32_t)lround(MIN(1.0, MAX(0.0, v))*255.0);}
uint32_t FHRGB(NSColor *color) {
    NSColor *c=[color colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    if (!c) return 0x7964ed;
    return (byteValue(c.redComponent)<<16) | (byteValue(c.greenComponent)<<8) | byteValue(c.blueComponent);
}
NSColor *FHPair(NSView *view,uint32_t light,uint32_t dark) {
    NSString *appearance=[view.effectiveAppearance bestMatchFromAppearancesWithNames:
        @[NSAppearanceNameAqua,NSAppearanceNameDarkAqua]];
    return FHColor([appearance isEqual:NSAppearanceNameDarkAqua] ? dark : light);
}
static NSBezierPath *roundBox(NSRect r,CGFloat radius) {
    return [NSBezierPath bezierPathWithRoundedRect:r xRadius:radius yRadius:radius];
}
static void fill(NSBezierPath *p, NSColor *c) { [c setFill]; [p fill]; }
static void stroke(NSBezierPath *p, NSColor *c, CGFloat w) { p.lineWidth=w; [c setStroke]; [p stroke]; }
static void wheel(NSPoint p) {
    for (int i=0;i<90;i++) {
        NSBezierPath *slice=[NSBezierPath bezierPath];
        [slice moveToPoint:p];
        [slice appendBezierPathWithArcWithCenter:p radius:10 startAngle:i*4 endAngle:i*4+5.7];
        [slice closePath];
        fill(slice,[NSColor colorWithCalibratedHue:i/90.0 saturation:.74 brightness:.96 alpha:1]);
    }
    NSGradient *g=[[NSGradient alloc] initWithStartingColor:NSColor.whiteColor
        endingColor:[NSColor.whiteColor colorWithAlphaComponent:0]];
    [g drawFromCenter:p radius:0 toCenter:p radius:10 options:0];
}

@implementation FHButton
- (BOOL)isFlipped { return YES; }
- (void)viewDidChangeEffectiveAppearance { [super viewDidChangeEffectiveAppearance]; self.needsDisplay=YES; }
- (void)resetCursorRects {
    [super resetCursorRects];
    if (self.enabled) [self addCursorRect:self.bounds cursor:NSCursor.pointingHandCursor];
}
- (void)setEnabled:(BOOL)enabled {
    [super setEnabled:enabled];
    [self.window invalidateCursorRectsForView:self];
    self.needsDisplay=YES;
}
- (void)drawFocusRingMask {
    if (_style==FHSwatch) [[NSBezierPath bezierPathWithOvalInRect:NSInsetRect(self.bounds,2,2)] fill];
    else [roundBox(NSInsetRect(self.bounds,1,1),10) fill];
}
- (void)drawRect:(NSRect)dirty {
    NSRect b=self.bounds;
    CGFloat cx=NSMidX(b),cy=NSMidY(b);
    BOOL down=self.highlighted;
    NSColor *ink=FHPair(self,0x212235,0xf5f4fc);
    NSColor *sub=FHPair(self,0x5b5c72,0xc8c7d7);
    NSColor *line=FHPair(self,0xd7d7e1,0x4c4c58);
    if (_style==FHSwatch) {
        NSColor *base=FHColor(_rgb);
        NSRect area=NSInsetRect(b,down?8:6,down?8:6);
        NSBezierPath *dot=[NSBezierPath bezierPathWithOvalInRect:area];
        NSGradient *grad=[[NSGradient alloc] initWithStartingColor:[base blendedColorWithFraction:.12 ofColor:NSColor.whiteColor]?:base
            endingColor:base];
        [grad drawInBezierPath:dot angle:90];
        stroke(dot,[NSColor.blackColor colorWithAlphaComponent:.07],1);
        if (_selected) {
            stroke([NSBezierPath bezierPathWithOvalInRect:NSInsetRect(b,2,2)],base,2.4);
            NSBezierPath *tick=[NSBezierPath bezierPath];
            tick.lineJoinStyle=NSLineJoinStyleRound; tick.lineCapStyle=NSLineCapStyleRound;
            [tick moveToPoint:NSMakePoint(cx-6.6,cy)];
            [tick lineToPoint:NSMakePoint(cx-1.8,cy+4.7)];
            [tick lineToPoint:NSMakePoint(cx+7.5,cy-5.1)];
            CGFloat luminance=.299*(_rgb>>16)+.587*((_rgb>>8)&255)+.114*(_rgb&255);
            stroke(tick,luminance>174?FHColor(0x302d36):NSColor.whiteColor,2.7);
        }
        return;
    }
    BOOL primary=(_style==FHPrimary), choose=(_style==FHChoose), custom=(_style==FHCustom);
    BOOL small=(_style==FHReveal);
    NSBezierPath *box=roundBox(NSInsetRect(b,.6,.6),primary?12:10);
    if (primary) {
        NSColor *c=self.enabled ? FHPair(self,down?0x4736c5:0x604ce5,down?0x5942d6:0x7260f1) :
            FHPair(self,0xeceaf8,0x343443);
        fill(box,c);
        ink=self.enabled ? NSColor.whiteColor : FHPair(self,0x77738e,0xaaa7c4);
    } else if (choose || custom) {
        fill(box,down?FHPair(self,0xecebf4,0x444450):FHPair(self,choose?0xffffff:0xf9f9fc,0x30303c));
        stroke(box,line,1);
        if (!self.enabled) ink=NSColor.disabledControlTextColor;
    } else {
        ink=self.enabled ? sub : NSColor.disabledControlTextColor;
        if (down) fill(box,[sub colorWithAlphaComponent:.08]);
    }
    NSFont *font=[NSFont systemFontOfSize:primary?15:(small?12:13.5)
        weight:primary?NSFontWeightSemibold:NSFontWeightMedium];
    NSDictionary *attrs=@{NSFontAttributeName:font,NSForegroundColorAttributeName:ink};
    NSSize size=[self.title sizeWithAttributes:attrs];
    NSString *symbol=choose?@"folder.badge.plus":(_style==FHRestore?@"arrow.counterclockwise":nil);
    NSImage *image=symbol ? [[NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil] copy]:nil;
    CGFloat offset=custom?28:(image?(choose?27:22):0);
    CGFloat x=round(cx-(size.width+offset)/2);
    if (custom) wheel(NSMakePoint(x+10,cy));
    if (image) {
        NSSize src=image.size;
        CGFloat w=choose?19:14, h=round(w*src.height/MAX(1,src.width));
        NSImage *mark=[NSImage imageWithSize:src flipped:NO drawingHandler:^BOOL(NSRect r) {
            [image drawInRect:r];
            [ink setFill]; NSRectFillUsingOperation(r,NSCompositingOperationSourceIn); return YES;
        }];
        [mark drawInRect:NSMakeRect(x,round(cy-h/2),w,h) fromRect:NSZeroRect
            operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
    }
    [self.title drawAtPoint:NSMakePoint(x+offset,round(cy-size.height/2)) withAttributes:attrs];
}
@end

@implementation FHCanvas
- (BOOL)isFlipped {return YES;}
- (BOOL)isOpaque {return YES;}
- (BOOL)mouseDownCanMoveWindow {return YES;}
- (void)mouseDown:(NSEvent *)event {
    [self.window makeFirstResponder:nil];
    [super mouseDown:event];
}
- (void)viewDidChangeEffectiveAppearance { [super viewDidChangeEffectiveAppearance]; self.needsDisplay=YES; }
- (void)drawRect:(NSRect)dirty {
    NSRect left=NSMakeRect(0,0,FHLeft,FHHeight);
    NSColor *line=FHPair(self,0xe4e4ee,0x41414d);
    [FHPair(self,0xffffff,0x1f1f27) setFill]; NSRectFill(self.bounds);
    NSColor *paper=FHPair(self,0xf7f7fc,0x24242e);
    NSColor *base=FHColor(_rgb);
    [NSGraphicsContext saveGraphicsState];
    NSRectClip(left);
    [paper setFill]; NSRectFill(left);
    NSPoint center=NSMakePoint(FHLeft/2.,173);
    NSGradient *glow=[[NSGradient alloc] initWithStartingColor:[base colorWithAlphaComponent:.2]
        endingColor:[base colorWithAlphaComponent:0]];
    [glow drawFromCenter:center radius:30 toCenter:center radius:227 options:NSGradientDrawsBeforeStartingLocation];
    for (int y=5;y<329;y+=14) for (int x=1;x<FHLeft;x+=14) {
        CGFloat factor=1-hypot(x-center.x,y-center.y)/174.;
        if(factor>0) fill([NSBezierPath bezierPathWithOvalInRect:NSMakeRect(x-.8,y-.8,1.6,1.6)],
            [NSColor.labelColor colorWithAlphaComponent:factor*.15]);
    }
    if (_dragOver) {
        NSBezierPath *drop=roundBox(NSMakeRect(13,36,FHLeft-26,FHHeight-50),17);
        CGFloat pattern[2]={6,5}; [drop setLineDash:pattern count:2 phase:0];
        fill(drop,[base colorWithAlphaComponent:.08]); stroke(drop,NSColor.controlAccentColor,2);
    }
    [NSGraphicsContext restoreGraphicsState];
    [line setFill]; NSRectFill(NSMakeRect(FHLeft-1,0,1,FHHeight));
    NSRectFill(NSMakeRect(346,302,354,1));
    NSBezierPath *hex=roundBox(NSMakeRect(540.5,230.5,159,41),10);
    fill(hex,FHPair(self,0xf9f9fc,0x30303c));
    stroke(hex,_invalid?NSColor.systemRedColor:(_editing?NSColor.keyboardFocusIndicatorColor:
         FHPair(self,0xd7d7e1,0x4c4c58)),(_editing||_invalid)?2:1);
    NSBezierPath *spot=[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(555,243,16,16)];
    fill(spot,base); stroke(spot,[NSColor.labelColor colorWithAlphaComponent:.12],1);
}
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
    if (_locked || ![sender.draggingPasteboard canReadObjectForClasses:@[NSURL.class]
        options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}]) return NSDragOperationNone;
    _dragOver=YES; self.needsDisplay=YES; return NSDragOperationCopy;
}
- (void)draggingExited:(id<NSDraggingInfo>)sender { _dragOver=NO; self.needsDisplay=YES; }
- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
    [self draggingExited:sender];
    NSArray *urls=[sender.draggingPasteboard readObjectsForClasses:@[NSURL.class]
        options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}];
    return !_locked && [_receiver acceptFolders:urls];
}
@end
