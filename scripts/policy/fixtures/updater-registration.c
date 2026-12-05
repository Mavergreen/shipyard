#include <CoreServices/CoreServices.h>
#include <limits.h>
#include <stdio.h>
#include <string.h>

int main(int argc, char **argv) {
    if (argc != 3) return 2;
    CFStringRef identifier = CFStringCreateWithCString(kCFAllocatorDefault, argv[1], kCFStringEncodingUTF8);
    if (!identifier) return 2;

    CFURLRef url = NULL;
    OSStatus status = LSFindApplicationForInfo(kLSUnknownCreator, identifier, NULL, NULL, &url);
    CFRelease(identifier);
    printf("identity\tlookup-osstatus\t%d\n", (int)status);
    if (status || !url) {
        if (url) CFRelease(url);
        puts("identity\tlookup-matches-installed-path\tno");
        return 1;
    }

    UInt8 path[PATH_MAX];
    Boolean readable = CFURLGetFileSystemRepresentation(url, true, path, sizeof(path));
    CFRelease(url);
    if (!readable) return 2;
    size_t length = strlen((const char *)path);
    if (length > 1 && path[length - 1] == '/') path[length - 1] = '\0';
    int matches = strcmp((const char *)path, argv[2]) == 0;
    printf("identity\tlookup-matches-installed-path\t%s\n", matches ? "yes" : "no");
    return matches ? 0 : 1;
}
