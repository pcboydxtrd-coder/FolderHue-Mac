#import "FolderStore.h"
#import <CommonCrypto/CommonDigest.h>
#import <sys/stat.h>
#import <sys/xattr.h>
#import <errno.h>

NSImage *FHImage(uint32_t rgb, NSInteger width) {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
        pixelsWide:width pixelsHigh:width bitsPerSample:8 samplesPerPixel:4
        hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace
        bitmapFormat:NSBitmapFormatAlphaNonpremultiplied bytesPerRow:4*width bitsPerPixel:32];
    if (!rep || !rep.bitmapData) return nil;
    drawFolder(rep.bitmapData, (int)width, rgb);
    NSBitmapImageRep *srgb = [rep bitmapImageRepByRetaggingWithColorSpace:NSColorSpace.sRGBColorSpace] ?: rep;
    srgb.size = NSMakeSize(512,512);
    NSImage *image = [[NSImage alloc] initWithSize:srgb.size];
    [image addRepresentation:srgb];
    return image;
}

BOOL FHIsFolder(NSURL *url) {
    if (!url.isFileURL || !url.path.length || [url.path isEqualToString:@"/"]) return NO;
    struct stat st;
    if (lstat(url.path.fileSystemRepresentation,&st) != 0 || !S_ISDIR(st.st_mode)) return NO;
    NSNumber *package=nil, *volume=nil;
    if (![url getResourceValue:&package forKey:NSURLIsPackageKey error:nil] ||
        ![url getResourceValue:&volume forKey:NSURLIsVolumeKey error:nil]) return NO;
    return !package.boolValue && !volume.boolValue;
}

static NSString *digest(NSData *data) {
    unsigned char hash[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes,(CC_LONG)data.length,hash);
    NSMutableString *text=[NSMutableString stringWithCapacity:64];
    for (unsigned i=0;i<sizeof(hash);i++) [text appendFormat:@"%02x",hash[i]];
    return text;
}

// Key backups by volume and folder identity so renaming a folder on the
// same local volume normally keeps Restore available, even after relaunch.
static NSURL *recordURL(NSURL *url, BOOL create) {
    struct stat st;
    if (lstat(url.path.fileSystemRepresentation,&st)!=0 || !S_ISDIR(st.st_mode)) return nil;
    NSString *volume=nil;
    [url getResourceValue:&volume forKey:NSURLVolumeUUIDStringKey error:nil];
    if (!volume.length) volume=[NSString stringWithFormat:@"device-%d",st.st_dev];
    NSString *key=[NSString stringWithFormat:@"%@:%llu:%lld:%ld",volume,
        (unsigned long long)st.st_ino,(long long)st.st_birthtimespec.tv_sec,st.st_birthtimespec.tv_nsec];
    NSURL *support=[NSFileManager.defaultManager URLForDirectory:NSApplicationSupportDirectory
        inDomain:NSUserDomainMask appropriateForURL:nil create:create error:nil];
    NSURL *dir=[support URLByAppendingPathComponent:@"FolderHue/Originals" isDirectory:YES];
    if (!dir) return nil;
    if (create && ![NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES
          attributes:@{NSFilePosixPermissions:@0700} error:nil]) return nil;
    NSString *name=[digest([key dataUsingEncoding:NSUTF8StringEncoding]) stringByAppendingPathExtension:@"plist"];
    return [dir URLByAppendingPathComponent:name isDirectory:NO];
}

BOOL FHCanRestore(NSURL *url) {
    NSURL *key=recordURL(url,NO);
    return key && [NSFileManager.defaultManager fileExistsAtPath:key.path];
}

// A Finder folder with a custom icon normally has a hidden "Icon" file
// ending in a carriage return. Read its resource fork only to detect changes
// made by another app. Never edit or remove this file ourselves.
static NSString *iconState(NSURL *url) {
    uint8_t data[32]={0};
    ssize_t count=getxattr(url.fileSystemRepresentation,"com.apple.FinderInfo",data,sizeof(data),0,XATTR_NOFOLLOW);
    if (count<0 && errno!=ENOATTR && errno!=ENOTSUP) return nil;
    BOOL flagged=count>=10 && (data[8]&0x04)!=0;
    NSURL *file=[url URLByAppendingPathComponent:@"Icon\r" isDirectory:NO];
    const char *path=file.fileSystemRepresentation;
    struct stat st;
    if (lstat(path,&st)!=0) return errno==ENOENT ? (flagged?@"custom":@"default") : nil;
    if (!S_ISREG(st.st_mode) || st.st_nlink!=1 || st.st_size!=0) return nil;
    ssize_t size=getxattr(path,"com.apple.ResourceFork",NULL,0,0,XATTR_NOFOLLOW);
    if (size<0 && errno!=ENOATTR && errno!=ENOTSUP) return nil;
    if (size<=0) return flagged ? @"custom" : @"default";
    if (size>32*1024*1024) return nil;
    NSMutableData *fork=[NSMutableData dataWithLength:(NSUInteger)size];
    if (getxattr(path,"com.apple.ResourceFork",fork.mutableBytes,(size_t)size,0,XATTR_NOFOLLOW)!=size) return nil;
    return digest(fork);
}

static BOOL saveRecord(NSDictionary *record,NSURL *file) {
    NSData *bytes=[NSPropertyListSerialization dataWithPropertyList:record
        format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
    return [bytes writeToURL:file options:NSDataWritingAtomic error:nil];
}

NSString *FHChange(NSURL *input,NSImage *icon) {
    if (!input.isFileURL) return @"Only local file URLs are supported.";
    NSURL *url=[NSURL fileURLWithPath:input.path isDirectory:YES];
    if (!FHIsFolder(url)) return @"Choose a regular folder, not an app, alias or disk.";
    if (![NSFileManager.defaultManager isWritableFileAtPath:url.path])
        return @"Finder needs write access to this folder.";
    NSWorkspace *workspace=NSWorkspace.sharedWorkspace;
    NSURL *file=recordURL(url,icon!=nil);
    if (!file) return @"Could not open the local backup folder.";
    BOOL exists=[NSFileManager.defaultManager fileExistsAtPath:file.path];
    NSMutableDictionary *record=exists ? [[NSDictionary dictionaryWithContentsOfURL:file] mutableCopy] : nil;
    if (exists && (![record[@"version"] isEqual:@1] || ![record[@"state"] isKindOfClass:NSString.class] ||
           ![record[@"original"] isKindOfClass:NSData.class]))
        return @"The original icon backup could not be verified.";
    if (!record && !icon) return @"No saved original for this folder on this Mac.";
    NSString *state=iconState(url);
    if (!state) return @"Could not safely inspect the current icon.";
    BOOL changed=record && ![record[@"state"] isEqual:state] && ![record[@"state"] isEqual:@"pending"];
    if (changed && !icon) return @"The icon changed outside FolderHue. It was left as is.";
    if (changed) {
        // Retain the earlier backup separately before starting a new session.
        NSURL *archive=[[file URLByDeletingLastPathComponent] URLByAppendingPathComponent:
            [NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"plist"]];
        if (![NSFileManager.defaultManager moveItemAtURL:file toURL:archive error:nil])
            return @"Could not preserve an older backup.";
        record=nil;
    }
    BOOL first=(record==nil);
    if (first) {
        NSData *original=[NSData data];
        if (![state isEqual:@"default"]) {
            NSImage *prior=[[workspace iconForFile:url.path] copy];
            prior.size=NSMakeSize(512,512);
            original=prior.TIFFRepresentation;
            if (!original.length || ![[[NSImage alloc] initWithData:original] isValid])
                return @"The original icon could not be backed up.";
        }
        record=[@{@"version":@1,@"state":@"pending",@"original":original} mutableCopy];
    }
    if (!icon) {
        NSData *original=record[@"original"];
        NSImage *prior=original.length ? [[NSImage alloc] initWithData:original] : nil;
        if (original.length && !prior.isValid) return @"The saved icon could not be decoded.";
        if (![[recordURL(url,NO) path] isEqual:file.path]) return @"The folder moved. Select it again.";
        if (![workspace setIcon:prior forFile:url.path options:0]) return @"Finder could not restore the icon.";
        if (![NSFileManager.defaultManager removeItemAtURL:file error:nil])
            return @"Icon restored, but the local backup could not be removed.";
        return nil;
    }
    NSString *before=record[@"state"];
    record[@"state"]=@"pending";
    if (!saveRecord(record,file)) return @"Could not save the original. The folder was left unchanged.";
    if (![[recordURL(url,NO) path] isEqual:file.path] || ![workspace setIcon:icon forFile:url.path options:0]) {
        if (first && [iconState(url) isEqual:state]) [NSFileManager.defaultManager removeItemAtURL:file error:nil];
        else if (!first) { record[@"state"]=before; saveRecord(record,file); }
        return @"Finder could not apply the icon. Check permissions and location.";
    }
    record[@"state"]=iconState(url) ?: @"pending";
    if (!saveRecord(record,file)) return @"Color applied. The original is saved, but its status could not be updated.";
    return nil;
}
