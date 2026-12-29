#include "Types.r"
#include "Processes.r"
resource 'SIZE' (-1) {
    reserved, acceptSuspendResumeEvents, reserved, canBackground,
    needsActivateOnFGSwitch, backgroundAndForeground, dontGetFrontClicks,
    ignoreChildDiedEvents, is32BitCompatible, notHighLevelEventAware,
    onlyLocalHLEvents, notStationeryAware, dontUseTextEditServices,
    reserved, reserved, reserved,
    4096 * 1024, 4096 * 1024
};
type 'SWDF' as 'STR ';
resource 'SWDF' (0, purgeable) { "Defender by Stefan Wessels" };
resource 'BNDL' (128, purgeable) {
    'SWDF', 0, { 'ICN#', { 0, 128 }, 'FREF', { 0, 128 } }
};
resource 'FREF' (128, purgeable) { 'APPL', 0, "" };
#include "Dialogs.r"
resource 'DITL' (128, purgeable) {
    {
        {85, 236, 105, 302}, Button {enabled,"OK"},
        {12, 76, 78, 304}, StaticText {disabled,"^0"}
    }
};
resource 'ALRT' (128, purgeable) {
    {80, 80, 200, 400}, 128,
    { OK, visible, silent, OK, visible, silent, OK, visible, silent, OK, visible, silent },
    alertPositionMainScreen
};
