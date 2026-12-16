#ifdef NDEBUG
#undef NDEBUG
#endif
// Optional macOS integration test. It only targets the temporary folder it creates.
#import "FolderStore.h"
#import <assert.h>
#import <stdio.h>
#import <sys/xattr.h>
static BOOL hasCustom(NSURL *url) {
    unsigned char info[32]={0};
    ssize_t n=getxattr(url.fileSystemRepresentation,"com.apple.FinderInfo",info,32,0,XATTR_NOFOLLOW);
    return n==32 && (info[8]&4)!=0;
}
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSFileManager *fm=NSFileManager.defaultManager;
        NSURL *base=[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
        NSString *name=[@"FolderHue-test-" stringByAppendingString:NSUUID.UUID.UUIDString];
        NSURL *u=[base URLByAppendingPathComponent:name isDirectory:YES];
        assert([fm createDirectoryAtURL:u withIntermediateDirectories:NO attributes:nil error:nil]);
        NSURL *file=[u URLByAppendingPathComponent:@"আঁকা.txt"];
        NSData *data=[@"untouched" dataUsingEncoding:NSUTF8StringEncoding];
        assert([data writeToURL:file atomically:YES]);
        assert(FHIsFolder(u) && !FHIsFolder(file) && !FHCanRestore(u) && !hasCustom(u));
        NSImage *red=FHImage(0xff2211,1024), *blue=FHImage(0x1166ff,1024);
        assert(red.isValid && blue.isValid);
        assert(FHChange(u,red)==nil && FHCanRestore(u) && hasCustom(u));
        assert(FHChange(u,blue)==nil && FHCanRestore(u) && hasCustom(u));
        assert(FHChange(u,nil)==nil && !FHCanRestore(u) && !hasCustom(u));
        assert([NSWorkspace.sharedWorkspace setIcon:red forFile:u.path options:0]);
        assert(FHChange(u,blue)==nil && FHCanRestore(u));
        assert(FHChange(u,nil)==nil && !FHCanRestore(u) && hasCustom(u));
        assert([[NSData dataWithContentsOfURL:file] isEqual:data]);
        assert([fm removeItemAtURL:u error:nil]);
        puts("Temporary test folder passed. Default, custom and repeated changes were checked.");
    }
    return 0;
}
