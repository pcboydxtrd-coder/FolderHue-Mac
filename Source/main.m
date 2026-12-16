#import "Controls.h"
#import "FolderStore.h"
#import <dispatch/dispatch.h>

static const uint32_t palette[] = {
    0xF55B66,0xFF8C47,0xF9C84B,0x76C95D,0x24BB90,0x26BCCA,
    0x439EF7,0x4665ED,0x7964ED,0xB465E7,0xF05A9E,0x697589
};
static NSArray<NSString *> *names(void) {
    return @[@"Coral",@"Tangerine",@"Honey",@"Leaf",@"Jade",@"Lagoon",
             @"Sky",@"Cobalt",@"Iris",@"Orchid",@"Berry",@"Slate"];
}
static NSString *hexCode(uint32_t value) {return [NSString stringWithFormat:@"#%06X",value];}

@interface FolderHue : NSObject <NSApplicationDelegate, NSWindowDelegate, NSTextFieldDelegate, FHDrop, NSMenuItemValidation> {
    NSWindow *_window;
    FHCanvas *_canvas;
    NSImageView *_preview;
    NSTextField *_title, *_detail, *_name, *_hex;
    FHButton *_choose, *_apply, *_restore, *_custom, *_reveal;
    NSMutableArray<FHButton *> *_swatches;
    NSArray<NSURL *> *_folders;
    uint32_t _rgb;
    BOOL _busy, _panelSync, _hasOriginal, _restored;
}
@end

@implementation FolderHue
- (NSMenu *)menuWithTitle:(NSString *)name parent:(NSMenu *)parent {
    NSMenu *menu=[[NSMenu alloc] initWithTitle:name];
    NSMenuItem *item=[parent addItemWithTitle:name action:NULL keyEquivalent:@""];
    item.submenu=menu;
    return menu;
}
- (void)buildMenu {
    NSMenu *bar=[[NSMenu alloc] initWithTitle:@""];
    NSMenu *app=[self menuWithTitle:@"FolderHue" parent:bar];
    [app addItemWithTitle:@"About FolderHue" action:@selector(orderFrontStandardAboutPanel:) keyEquivalent:@""];
    [app addItem:NSMenuItem.separatorItem];
    [app addItemWithTitle:@"Hide FolderHue" action:@selector(hide:) keyEquivalent:@"h"];
    [app addItemWithTitle:@"Quit FolderHue" action:@selector(terminate:) keyEquivalent:@"q"];
    NSMenu *file=[self menuWithTitle:@"File" parent:bar];
    [file addItemWithTitle:@"Choose Folders…" action:@selector(choose:) keyEquivalent:@"o"].target=self;
    [file addItemWithTitle:@"Show in Finder" action:@selector(reveal:) keyEquivalent:@"r"].target=self;
    [file addItemWithTitle:@"Clear Selection" action:@selector(clear:) keyEquivalent:@""].target=self;
    [file addItem:NSMenuItem.separatorItem];
    [file addItemWithTitle:@"Apply Color" action:@selector(apply:) keyEquivalent:@"\r"].target=self;
    [file addItemWithTitle:@"Restore Original" action:@selector(restore:) keyEquivalent:@""].target=self;
    [file addItem:NSMenuItem.separatorItem];
    [file addItemWithTitle:@"Close" action:@selector(performClose:) keyEquivalent:@"w"];
    NSMenu *edit=[self menuWithTitle:@"Edit" parent:bar];
    [edit addItemWithTitle:@"Undo" action:@selector(undo:) keyEquivalent:@"z"];
    [edit addItemWithTitle:@"Redo" action:@selector(redo:) keyEquivalent:@"Z"];
    [edit addItem:NSMenuItem.separatorItem];
    [edit addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
    [edit addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
    [edit addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
    [edit addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
    [edit addItem:NSMenuItem.separatorItem];
    [edit addItemWithTitle:@"Custom Color…" action:@selector(custom:) keyEquivalent:@"k"].target=self;
    [edit addItemWithTitle:@"Copy Color Code" action:@selector(copyCode:) keyEquivalent:@"C"].target=self;
    NSMenu *window=[self menuWithTitle:@"Window" parent:bar];
    [window addItemWithTitle:@"Minimize" action:@selector(performMiniaturize:) keyEquivalent:@"m"];
    NSApp.windowsMenu=window;
    NSApp.mainMenu=bar;
}
- (BOOL)validateMenuItem:(NSMenuItem *)item {
    SEL action=item.action;
    if (action==@selector(copyCode:)) return YES;
    if (_busy || _window.attachedSheet) return NO;
    if (action==@selector(reveal:) || action==@selector(clear:)) return _folders.count>0;
    if (action==@selector(apply:)) return _apply.enabled;
    if (action==@selector(restore:)) return _restore.enabled;
    return YES;
}
- (NSTextField *)label:(NSString *)text frame:(NSRect)frame font:(CGFloat)size
                 weight:(NSFontWeight)weight align:(NSTextAlignment)alignment {
    NSTextField *f=[NSTextField labelWithString:text];
    f.font=[NSFont systemFontOfSize:size weight:weight]; f.frame=frame;
    f.alignment=alignment; f.lineBreakMode=NSLineBreakByTruncatingMiddle;
    f.usesSingleLineMode=YES; f.selectable=NO;
    [_canvas addSubview:f];
    return f;
}
- (FHButton *)button:(NSString *)text style:(FHStyle)style frame:(NSRect)frame action:(SEL)action {
    FHButton *b=[[FHButton alloc] initWithFrame:frame];
    b.title=text; b.style=style; b.bordered=NO; b.target=self; b.action=action;
    [b setButtonType:NSButtonTypeMomentaryChange];
    b.focusRingType=NSFocusRingTypeExterior;
    [_canvas addSubview:b];
    return b;
}
- (void)applicationWillFinishLaunching:(NSNotification *)note {
    [self buildMenu];
    NSRect r=NSMakeRect(0,0,FHWidth,FHHeight);
    _window=[[NSWindow alloc] initWithContentRect:r styleMask:NSWindowStyleMaskTitled |
        NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskFullSizeContentView
        backing:NSBackingStoreBuffered defer:NO];
    _window.releasedWhenClosed=NO; _window.title=@"FolderHue";
    _window.titleVisibility=NSWindowTitleHidden; _window.titlebarAppearsTransparent=YES;
    _window.movableByWindowBackground=YES; _window.delegate=self;
    _window.tabbingMode=NSWindowTabbingModeDisallowed;
    _canvas=[[FHCanvas alloc] initWithFrame:r];
    _canvas.receiver=self;
    [_canvas registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
    _window.contentView=_canvas;
    _preview=[[NSImageView alloc] initWithFrame:NSMakeRect(43,61,224,224)];
    _preview.imageScaling=NSImageScaleProportionallyUpOrDown;
    [_preview setAccessibilityLabel:@"Folder color preview"];
    [_canvas addSubview:_preview];
    _title=[self label:@"" frame:NSMakeRect(17,288,276,27) font:18 weight:NSFontWeightSemibold align:NSTextAlignmentCenter];
    _detail=[self label:@"" frame:NSMakeRect(17,318,276,22) font:13 weight:NSFontWeightRegular align:NSTextAlignmentCenter];
    _detail.textColor=NSColor.secondaryLabelColor;
    _choose=[self button:@"Choose Folders…" style:FHChoose frame:NSMakeRect(59,356,192,40) action:@selector(choose:)];
    _choose.toolTip=@"Select one or more folders (⌘O)";
    _reveal=[self button:@"Show in Finder" style:FHReveal frame:NSMakeRect(17,405,276,33) action:@selector(reveal:)];
    _reveal.toolTip=@"Show selected folders in Finder (⌘R)";
    [self label:@"Folder color" frame:NSMakeRect(344,45,235,36) font:25 weight:NSFontWeightBold align:NSTextAlignmentLeft];
    _name=[self label:@"" frame:NSMakeRect(569,55,132,22) font:14 weight:NSFontWeightMedium align:NSTextAlignmentRight];
    _name.textColor=NSColor.secondaryLabelColor;
    _swatches=[NSMutableArray array];
    for (NSInteger i=0;i<12;i++) {
        FHButton *s=[self button:names()[i] style:FHSwatch
            frame:NSMakeRect(345+(i%6)*61,99+(i/6)*58,50,50) action:@selector(swatch:)];
        s.rgb=palette[i]; s.tag=i;
        s.toolTip=[NSString stringWithFormat:@"%@   %@",s.title,hexCode(s.rgb)];
        [s setAccessibilityLabel:s.title]; [_swatches addObject:s];
    }
    _custom=[self button:@"Custom Color…" style:FHCustom frame:NSMakeRect(346,230,181,42) action:@selector(custom:)];
    _hex=[[NSTextField alloc] initWithFrame:NSMakeRect(582,241,107,24)];
    _hex.font=[NSFont monospacedSystemFontOfSize:15 weight:NSFontWeightMedium];
    _hex.bordered=NO; _hex.drawsBackground=NO; _hex.focusRingType=NSFocusRingTypeNone;
    _hex.usesSingleLineMode=YES; _hex.delegate=self;
    _hex.toolTip=@"Type six hexadecimal digits, for example #7964ED";
    [_hex setAccessibilityLabel:@"Hex color code"];
    [_canvas addSubview:_hex];
    _apply=[self button:@"Apply Color" style:FHPrimary frame:NSMakeRect(346,329,354,46) action:@selector(apply:)];
    _apply.toolTip=@"Apply the previewed color (⌘Return)";
    _restore=[self button:@"Restore Original" style:FHRestore frame:NSMakeRect(346,386,354,39) action:@selector(restore:)];
    _restore.toolTip=@"Restore icons saved by FolderHue on this Mac";
    _window.initialFirstResponder=_choose;
    [_window center];
    NSNumber *last=[NSUserDefaults.standardUserDefaults objectForKey:@"LastColor"];
    [self setRGB:last ? (last.unsignedIntValue&0xffffff) : palette[8] syncText:YES];
    [self refreshSelection];
}
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    [_window makeKeyAndOrderFront:nil]; [NSApp activateIgnoringOtherApps:YES];
}
- (void)application:(NSApplication *)app openURLs:(NSArray<NSURL *> *)urls {
    [_window makeKeyAndOrderFront:nil];
    [self acceptFolders:urls];
}
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {return YES;}
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
    if (_busy) {NSBeep(); return NSTerminateCancel;}
    return NSTerminateNow;
}
- (BOOL)windowShouldClose:(NSWindow *)window {if (_busy) NSBeep(); return !_busy;}
- (void)updateButtons {
    _canvas.locked=_busy;
    _choose.enabled=!_busy;
    _custom.enabled=!_busy;
    if (_hex.enabled==_busy) _hex.enabled=!_busy;
    for (FHButton *button in _swatches) button.enabled=!_busy;
    _apply.enabled=(!_busy && _folders.count>0 && !_canvas.invalid && !_restored);
    _restore.enabled=(!_busy && _hasOriginal);
    _reveal.enabled=(!_busy && _folders.count>0);
    if (!_busy) {
        _apply.title=_folders.count>1?[NSString stringWithFormat:@"Apply to %lu Folders",(unsigned long)_folders.count]:@"Apply Color";
        _apply.needsDisplay=YES;
    }
}
- (void)refreshSelection {
    NSUInteger n=_folders.count;
    _reveal.hidden=(n==0); _reveal.title=@"Show in Finder";
    _choose.title=n?@"Change Selection…":@"Choose Folders…";
    _title.toolTip=nil; _detail.toolTip=nil;
    if (n==0) {
        _title.stringValue=@"Drop folders here"; _detail.stringValue=@"or";
    } else if(n==1) {
        NSURL *u=_folders.firstObject;
        _title.stringValue=u.lastPathComponent;
        _detail.stringValue=u.path.stringByDeletingLastPathComponent.stringByAbbreviatingWithTildeInPath;
        _title.toolTip=u.path; _detail.toolTip=u.path;
    } else {
        _title.stringValue=[NSString stringWithFormat:@"%lu folders selected",(unsigned long)n];
        NSArray *names=[_folders valueForKey:@"lastPathComponent"];
        _detail.stringValue=[names componentsJoinedByString:@", "];
        _detail.toolTip=[[_folders valueForKey:@"path"] componentsJoinedByString:@"\n"];
    }
    _hasOriginal=NO;
    for(NSURL *u in _folders) if(FHCanRestore(u)) { _hasOriginal=YES; break; }
    [self updateButtons];
}
- (void)setRGB:(uint32_t)rgb syncText:(BOOL)sync {
    _rgb=rgb; _canvas.rgb=rgb; _canvas.invalid=NO; _canvas.needsDisplay=YES;
    _restored=NO;
    _preview.image=FHImage(rgb,448);
    _name.stringValue=@"Custom"; _name.textColor=NSColor.secondaryLabelColor;
    for (FHButton *button in _swatches) {
        button.selected=(button.rgb==rgb);
        if (button.selected) _name.stringValue=button.title;
        [button setAccessibilityLabel:button.selected ? [button.title stringByAppendingString:@", selected"] : button.title];
        button.needsDisplay=YES;
    }
    if (sync) _hex.stringValue=hexCode(rgb);
    if (!_panelSync && NSColorPanel.sharedColorPanelExists && NSColorPanel.sharedColorPanel.visible) {
        _panelSync=YES; NSColorPanel.sharedColorPanel.color=FHColor(rgb); _panelSync=NO;
    }
    _reveal.title=@"Show in Finder"; _reveal.needsDisplay=YES;
    [self updateButtons];
}
- (void)swatch:(FHButton *)sender {
    [_window makeFirstResponder:nil]; [self setRGB:sender.rgb syncText:YES];
}
- (void)custom:(id)sender {
    [_window makeFirstResponder:nil];
    NSColorPanel *panel=NSColorPanel.sharedColorPanel;
    panel.showsAlpha=NO; panel.continuous=YES;
    _panelSync=YES; panel.color=FHColor(_rgb); _panelSync=NO;
    [panel setTarget:self]; [panel setAction:@selector(panelChanged:)];
    [panel makeKeyAndOrderFront:nil];
}
- (void)panelChanged:(NSColorPanel *)sender {
    if (_panelSync || _busy) return;
    _panelSync=YES;
    [self setRGB:FHRGB(sender.color) syncText:YES];
    _panelSync=NO;
}
- (void)controlTextDidBeginEditing:(NSNotification *)note {
    _canvas.editing=YES; _canvas.needsDisplay=YES;
}
- (void)controlTextDidChange:(NSNotification *)note {
    uint32_t rgb;
    NSString *text=[_hex.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (parseColor(text.UTF8String,&rgb)) {
        [self setRGB:rgb syncText:NO];
    } else {
        _canvas.invalid=YES; _canvas.needsDisplay=YES;
        _name.stringValue=@"Use 6 hex digits"; _name.textColor=NSColor.systemRedColor;
        [self updateButtons];
    }
}
- (void)controlTextDidEndEditing:(NSNotification *)note {
    _canvas.editing=NO; _canvas.needsDisplay=YES;
    if (!_canvas.invalid) _hex.stringValue=hexCode(_rgb);
}
- (void)copyCode:(id)sender {
    [NSPasteboard.generalPasteboard clearContents];
    [NSPasteboard.generalPasteboard setString:hexCode(_rgb) forType:NSPasteboardTypeString];
}
- (void)alert:(NSString *)title detail:(NSString *)details {
    NSAlert *a=[NSAlert new]; a.messageText=title; a.informativeText=details;
    [a addButtonWithTitle:@"OK"];
    [a beginSheetModalForWindow:_window completionHandler:nil];
}
- (BOOL)acceptFolders:(NSArray<NSURL *> *)urls {
    if (_busy || _window.attachedSheet) return NO;
    NSMutableOrderedSet *valid=[NSMutableOrderedSet orderedSet];
    for (NSURL *url in urls) {
        if (FHIsFolder(url)) [valid addObject:url.URLByStandardizingPath];
    }
    if (!valid.count) {
        [self alert:@"Choose a folder" detail:@"Drop regular folders from Finder. Files, apps, disks and symbolic links are skipped."];
        return NO;
    }
    _folders=valid.array;
    [_window makeFirstResponder:nil];
    if (_restored) [self setRGB:_rgb syncText:YES];
    [self refreshSelection];
    if (valid.count<urls.count)
        [self alert:@"Only folders were selected" detail:@"Files, apps, disks, links and duplicate items were skipped."];
    return YES;
}
- (void)choose:(id)sender {
    if (_busy) return;
    NSOpenPanel *p=[NSOpenPanel openPanel];
    p.canChooseFiles=NO; p.canChooseDirectories=YES;
    p.treatsFilePackagesAsDirectories=NO; p.allowsMultipleSelection=YES;
    p.resolvesAliases=NO; p.prompt=@"Choose"; p.message=@"Select one or more folders to customize.";
    [p beginSheetModalForWindow:_window completionHandler:^(NSModalResponse result) {
        if (result==NSModalResponseOK) {
            NSArray *chosen=p.URLs;
            dispatch_async(dispatch_get_main_queue(), ^{[self acceptFolders:chosen];});
        }
    }];
}
- (void)clear:(id)sender {
    _folders=@[];
    if (_restored) [self setRGB:_rgb syncText:YES];
    [self refreshSelection];
}
- (void)reveal:(id)sender {
    if (_folders.count) [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:_folders];
}
- (void)apply:(id)sender {
    if (_apply.enabled) [self changeFolders:NO];
}
- (void)restore:(id)sender {
    if (_restore.enabled) [self changeFolders:YES];
}
- (void)changeFolders:(BOOL)restore {
    [_window makeFirstResponder:nil];
    if (NSColorPanel.sharedColorPanelExists) [NSColorPanel.sharedColorPanel orderOut:nil];
    NSArray<NSURL *> *selection=[_folders copy];
    uint32_t value=_rgb;
    NSImage *art=restore ? nil : FHImage(value,1024);
    if (!restore && !art) {
        [self alert:@"Could not draw the icon" detail:@"Close other apps and try again."];
        return;
    }
    _busy=YES; _apply.title=restore ? @"Restoring…" : @"Applying…";
    [self updateButtons];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        NSMutableArray<NSString *> *errors=[NSMutableArray array];
        NSUInteger done=0,skipped=0;
        for (NSURL *url in selection) @autoreleasepool {
            if (restore && !FHCanRestore(url)) {skipped++; continue;}
            NSString *reason=FHChange(url,art);
            if (reason) [errors addObject:[NSString stringWithFormat:@"%@ — %@",url.lastPathComponent,reason]];
            else done++;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_busy=NO;
            [self refreshSelection];
            if (done) {
                if (restore && done==selection.count) {
                    self->_restored=YES;
                    self->_preview.image=selection.count==1 ? [NSWorkspace.sharedWorkspace iconForFile:selection.firstObject.path] :
                        [NSImage imageNamed:NSImageNameFolder];
                    self->_name.stringValue=@"Restored";
                    for (FHButton *swatch in self->_swatches) {
                        swatch.selected=NO;
                        [swatch setAccessibilityLabel:swatch.title];
                        swatch.needsDisplay=YES;
                    }
                    [self updateButtons];
                } else if (!restore) {
                    [NSUserDefaults.standardUserDefaults setObject:@(value) forKey:@"LastColor"];
                }
                self->_reveal.title=(errors.count || skipped) ? @"Show in Finder" :
                    (restore ? @"Restored  ·  Show in Finder" : @"Color applied  ·  Show in Finder");
                self->_reveal.needsDisplay=YES;
            }
            if (errors.count || skipped) {
                NSString *title=[NSString stringWithFormat:@"%lu of %lu folders %@",(unsigned long)done,
                    (unsigned long)selection.count,restore ? @"restored":@"updated"];
                NSMutableArray *messages=[[errors subarrayWithRange:NSMakeRange(0,MIN(errors.count,5))] mutableCopy];
                if (errors.count>5) [messages addObject:[NSString stringWithFormat:@"… and %lu more.",(unsigned long)errors.count-5]];
                if (skipped) [messages addObject:[NSString stringWithFormat:@"No original was saved for %lu folders.",(unsigned long)skipped]];
                [self alert:title detail:[messages componentsJoinedByString:@"\n\n"]];
            }
        });
    });
}
@end

int main(void) {
    @autoreleasepool {
        NSApplication *app=NSApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        __attribute__((objc_precise_lifetime)) FolderHue *delegate=[FolderHue new];
        app.delegate=delegate; [app run];
    }
    return 0;
}
