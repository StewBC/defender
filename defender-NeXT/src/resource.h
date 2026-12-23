#ifndef RESOURCE_H
#define RESOURCE_H

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/param.h>
#include <unistd.h>

#ifndef X_OK
#define X_OK 1
#endif

/* Workspace's Terminal can supply "-Defender" in the launch directory.
 * The link in /me/Apps must share files with the actual NFS binary. */
static int resource_path(char *path,const char *name,const char *file)
{
    const char *search,*end;
    char candidate[MAXPATHLEN],resolved[MAXPATHLEN],*base;
    if (!name) return 0;
    if (*name=='-') name++;
    if (!*name) return 0;
    if (!strchr(name,'/') && access(name,X_OK)!=0) {
        search=getenv("PATH");
        while (search) {
            int len;
            end=strchr(search,':');
            len=end ? end-search : strlen(search);
            if (len && len+1+strlen(name)<sizeof(candidate)) {
                memcpy(candidate,search,len);
                sprintf(candidate+len,"/%s",name);
                if (!access(candidate,X_OK)) { name=candidate; break; }
            }
            search=end ? end+1 : NULL;
        }
    }
    if (!realpath(name,resolved)) return 0;
    base=strrchr(resolved,'/');
    base=base ? base+1 : resolved;
    if (base-resolved+strlen(file)+1>sizeof(resolved)) return 0;
    strcpy(base,file);
    strcpy(path,resolved);
    return 1;
}

#endif
