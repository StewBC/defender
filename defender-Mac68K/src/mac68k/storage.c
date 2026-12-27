#include <Script.h>
#include "storage.h"
#include <Files.h>
#include <Folders.h>

static OSErr locate(int kind, FSSpec *file)
{
    short volume;
    long directory;
    OSErr err = FindFolder(kOnSystemDisk,kPreferencesFolderType,kDontCreateFolder,
                           &volume,&directory);
    if (err) return err;
    return FSMakeFSSpec(volume,directory,
        kind == FILE_SCORE ? "\pDefender High Scores" : "\pDefender Keys",file);
}

int storage_read(int kind, void *bytes, long length)
{
    FSSpec file;
    short ref;
    if (locate(kind,&file) || FSpOpenDF(&file,fsRdPerm,&ref)) return 0;
    long size;
    int ok = !GetEOF(ref,&size) && size == length && !FSRead(ref,&size,bytes) && size == length;
    FSClose(ref);
    return ok;
}

int storage_write(int kind, const void *bytes, long length)
{
    FSSpec file;
    short ref;
    OSErr err = locate(kind,&file);
    if (err == fnfErr) err = FSpCreate(&file,'SWDF','pref',smSystemScript);
    if (err || FSpOpenDF(&file,fsWrPerm,&ref)) return 0;
    long size = length;
    int ok = !FSWrite(ref,&size,bytes) && size == length && !SetEOF(ref,length);
    return !FSClose(ref) && ok;
}
