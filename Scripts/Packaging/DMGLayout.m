// Build-only Finder metadata for the read-only installer. No Apple Events.
// File format reference: https://metacpan.org/dist/Mac-Finder-DSStore/view/DSStoreFormat.pod
#import <CoreServices/CoreServices.h>
#import <Foundation/Foundation.h>

static void check(BOOL success, NSString *reason) {
    if (!success) {
        fprintf(stderr, "Orbit DMG: %s\n", reason.UTF8String);
        exit(1);
    }
}

static void add32(NSMutableData *data, uint32_t value) {
    uint32_t encoded = CFSwapInt32HostToBig(value);
    [data appendBytes:&encoded length:4];
}

static void add16(NSMutableData *data, uint16_t value) {
    uint16_t encoded = CFSwapInt16HostToBig(value);
    [data appendBytes:&encoded length:2];
}

static uint32_t read32(NSData *data, NSUInteger offset) {
    uint32_t encoded;
    [data getBytes:&encoded range:NSMakeRange(offset, 4)];
    return CFSwapInt32BigToHost(encoded);
}

static uint16_t read16(NSData *data, NSUInteger offset) {
    uint16_t encoded;
    [data getBytes:&encoded range:NSMakeRange(offset, 2)];
    return CFSwapInt16BigToHost(encoded);
}

// Use macOS to encode volume creation time, CNIDs and Unicode data for icvp.
// Strip the host mount point (19) and the enclosing writable image (20).
// Both fields otherwise include absolute paths from the build machine.
static NSData *backgroundAlias(NSURL *root, NSURL *image) {
    FSRef rootRef, imageRef;
    AliasHandle alias;
    check(CFURLGetFSRef((__bridge CFURLRef)root, &rootRef) &&
          CFURLGetFSRef((__bridge CFURLRef)image, &imageRef) &&
          FSNewAlias(&rootRef, &imageRef, &alias) == noErr, @"Cannot create Finder alias");
    NSData *raw = [NSData dataWithBytes:*alias length:GetAliasSize(alias)];
    DisposeHandle((Handle)alias);
    check(read16(raw, 6) == 2, @"Unexpected Finder alias version");
    NSMutableData *result = [[raw subdataWithRange:NSMakeRange(0, 150)] mutableCopy];
    for (NSUInteger p = 150; p + 4 <= raw.length;) {
        uint16_t tag = read16(raw, p), count = read16(raw, p + 2);
        NSUInteger size = 4 + count + count % 2;
        if (tag == 19) {
            add16(result, tag);
            add16(result, 14);
            [result appendBytes:"/Volumes/Orbit" length:14];
        } else if (tag != 20) {
            [result appendData:[raw subdataWithRange:NSMakeRange(p, size)]];
        }
        p += size;
    }
    uint16_t length = CFSwapInt16HostToBig((uint16_t)result.length);
    [result replaceBytesInRange:NSMakeRange(4, 2) withBytes:&length];
    return result;
}

static NSData *bookmark(NSData *alias) {
    NSData *result = CFBridgingRelease(CFURLCreateBookmarkDataFromAliasRecord(NULL, (__bridge CFDataRef)alias));
    check(result != nil, @"Cannot convert Finder alias");
    return result;
}

static NSData *plist(NSDictionary *dict) {
    return [NSPropertyListSerialization dataWithPropertyList:dict
        format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
}

static void record(NSMutableData *dest, NSString *name, const char *code, NSData *blob) {
    add32(dest, (uint32_t)name.length);
    [dest appendData:[name dataUsingEncoding:NSUTF16BigEndianStringEncoding]];
    [dest appendBytes:code length:8];
    if (blob) {
        add32(dest, (uint32_t)blob.length);
        [dest appendData:blob];
    }
}

static NSData *position(int x) {
    NSMutableData *pos = [NSMutableData data];
    add32(pos, x);
    add32(pos, 192);
    add32(pos, 0xffffffff);
    add32(pos, 0xffff0000);
    return pos;
}

static NSData *store(NSData *alias) {
    NSMutableData *data = [NSMutableData data];
    // Buddy allocator header. All offsets are measured from byte four.
    add32(data, 1);
    [data appendBytes:"Bud1" length:4];
    for (int i = 0; i < 3; i++) add32(data, 2048);
    data.length = 4 + 32;
    const int count = 7;
    // DSDB master at 32, pointing to a single 4 KiB leaf in block #2.
    add32(data, 2);
    add32(data, 0);
    add32(data, count);
    add32(data, 1);
    add32(data, 4096);
    data.length = 4 + 2048;
    add32(data, 3);
    add32(data, 0);
    add32(data, 2048 | 11);
    add32(data, 32 | 5);
    add32(data, 4096 | 12);
    data.length = 4 + 2048 + 8 + 256 * 4;
    add32(data, 1);
    [data appendBytes:"\004DSDB" length:5];
    add32(data, 1);
    for (int i = 0; i < 32; i++) {
        BOOL available = (i >= 6 && i <= 10) || (i >= 13 && i <= 30);
        add32(data, available);
        if (available) add32(data, 1u << i);
    }
    data.length = 4 + 4096;
    add32(data, 0);
    add32(data, count);
    record(data, @".", "bwspblob", plist(@{
        @"WindowBounds": @"{{160, 100}, {640, 460}}", @"ShowStatusBar": @NO,
        @"ShowToolbar": @NO, @"ShowSidebar": @NO, @"ShowTabView": @NO,
        @"ShowPathbar": @NO, @"SidebarWidth": @0.0
    }));
    record(data, @".", "icvpblob", plist(@{
        @"backgroundType": @2, @"backgroundImageAlias": alias,
        @"backgroundColorRed": @0.15, @"backgroundColorGreen": @0.15, @"backgroundColorBlue": @0.38,
        @"viewOptionsVersion": @1, @"arrangeBy": @"none", @"labelOnBottom": @YES,
        @"showIconPreview": @YES, @"showItemInfo": @NO, @"iconSize": @104.0, @"textSize": @14.0,
        @"gridSpacing": @100.0, @"gridOffsetX": @0.0, @"gridOffsetY": @0.0,
        @"scrollPositionX": @0.0, @"scrollPositionY": @0.0
    }));
    record(data, @".", "pBBkblob", bookmark(alias));
    record(data, @".", "vSrnlong", nil);
    add32(data, 1);
    record(data, @".", "vstltype", nil);
    [data appendBytes:"icnv" length:4];
    record(data, @"Applications", "Ilocblob", position(478));
    record(data, @"Orbit.app", "Ilocblob", position(162));
    check(data.length <= 4 + 8192, @"Finder records exceed a single leaf");
    data.length = 4 + 8192;
    return data;
}

static void verify(NSData *data, NSURL *root, NSURL *image) {
    check(data.length == 8196 && read32(data, 4) == 'Bud1' && read32(data, 36) == 2 &&
          read32(data, 4104) == 7, @"Bad Finder store");
    for (NSString *path in @[@"/Users/", @"/private/", @"/var/folders/"]) {
        check([data rangeOfData:[path dataUsingEncoding:NSUTF8StringEncoding] options:0
                       range:NSMakeRange(0, data.length)].location == NSNotFound, @"Builder path in image");
    }
    NSUInteger p = 4108;
    int validated = 0;
    for (int i = 0; i < 7; i++) {
        p += 4 + read32(data, p) * 2;
        uint32_t key = read32(data, p), type = read32(data, p + 4);
        p += 8;
        if (type != 'blob') { p += 4; continue; }
        NSUInteger count = read32(data, p);
        NSData *value = [data subdataWithRange:NSMakeRange(p + 4, count)];
        p += 4 + count;
        if (key == 'Iloc') {
            check([value isEqualToData:position(i == 5 ? 478 : 162)], @"Wrong icon position");
            validated++;
        }
        if (key == 'icvp' || key == 'pBBk') {
            if (key == 'icvp') {
                NSDictionary *dict = [NSPropertyListSerialization propertyListWithData:value
                    options:0 format:NULL error:NULL];
                value = bookmark(dict[@"backgroundImageAlias"]);
            }
            NSURL *target = [NSURL URLByResolvingBookmarkData:value
                options:NSURLBookmarkResolutionWithoutUI | NSURLBookmarkResolutionWithoutMounting
                relativeToURL:root bookmarkDataIsStale:NULL error:NULL];
            check([[target URLByResolvingSymlinksInPath].path isEqualToString:image.path], @"Background does not resolve on mounted volume");
            validated++;
        }
    }
    check(validated == 4, @"Missing icon or background records");
}

int main(int argc, char **argv) {
    @autoreleasepool {
        check(argc == 3, @"Expected mode and volume");
        NSURL *root = [[NSURL fileURLWithPath:@(argv[2]) isDirectory:YES] URLByResolvingSymlinksInPath];
        NSURL *image = [root URLByAppendingPathComponent:@".background/Orbit.tiff"];
        NSURL *layout = [root URLByAppendingPathComponent:@".DS_Store"];
        if (strcmp(argv[1], "write") == 0) {
            NSData *data = store(backgroundAlias(root, image));
            check([data writeToURL:layout atomically:NO], @"Cannot save layout");
        }
        verify([NSData dataWithContentsOfURL:layout], root, image);
        return 0;
    }
}
