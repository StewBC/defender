/* Minimal Objective-C type compatibility for compiling the portable NeXT C
 * modules with Emscripten. Only opaque ids are used by those C modules; the
 * platform and wave handlers in defender-web/src are plain C. */
#ifndef DEFENDER_WEB_OBJC_OBJC_H
#define DEFENDER_WEB_OBJC_OBJC_H

typedef void *id;
typedef int BOOL;

#ifndef YES
#define YES 1
#endif
#ifndef NO
#define NO 0
#endif
#ifndef nil
#define nil ((id)0)
#endif

#endif
