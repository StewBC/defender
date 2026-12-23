//
//  WCInputManager.m
//  defender
//
//  Created by Stefan Wessels on 2014-11-02.
//  Copyright (c) 2014 Wessels Consulting Ltd. All rights reserved.
//

/*---------------------------------------------------------------------------*\
 This needs work.  Attached devices need to be checked for analog controls and
 the ranges for these controls.  Currently any control that doesn't do a range
 greater than 16,384 will not be picked up correctly as I quite arbitrarily
 chose that number as a dead-zone number.  This config lets me use my 360
 controller with the driver from http://tattiebogle.net/
\*---------------------------------------------------------------------------*/

#import "WCInputManager.h"

/*---------------------------------------------------------------------------*/
WCJoyMap g_joyMap[] =
{
	{1, 49, -1}, // INPUT_UP,
	{1, 49,  1}, // INPUT_DOWN,
	{9,  3,  1}, // INPUT_THRUST
	{9,  1,  1}, // INPUT_FIRE,
	{9,  4,  1}, // INPUT_FLIP,
	{9,  2,  1}, // INPUT_SMARTBOMB,
	{9,  6,  1}, // INPUT_HYPER,
	{9,  9,  1}, // INPUT_1PLAYER
	{9, 10,  1}, // INPUT_2PLAYER
	{1, 48,  1}, // INPUT_RIGHT,
	{1, 48, -1}, // INPUT_LEFT,
	{1, 53,  1}, // INPUT_SELECT,
	{1, 50,  1}, // INPUT_CANCEL,
};
UInt32 g_numJoyCntrls = sizeof(g_joyMap) / sizeof(g_joyMap[0]);

UInt32 g_keyMap[] =
{
	kHIDUsage_KeyboardUpArrow,			// INPUT_UP,
	kHIDUsage_KeyboardDownArrow,		// INPUT_DOWN,
	kHIDUsage_KeyboardLeftGUI,			// INPUT_THRUST
	kHIDUsage_KeyboardLeftShift,		// INPUT_FIRE,
	kHIDUsage_KeyboardLeftControl,		// INPUT_FLIP,
	kHIDUsage_KeyboardLeftAlt,			// INPUT_SMARTBOMB,
	kHIDUsage_KeyboardZ,				// INPUT_HYPER,
	kHIDUsage_Keyboard1,				// INPUT_1PLAYER
	kHIDUsage_Keyboard2,				// INPUT_2PLAYER
	kHIDUsage_KeyboardRightArrow,		// INPUT_RIGHT,
	kHIDUsage_KeyboardLeftArrow,		// INPUT_LEFT,
	kHIDUsage_KeyboardReturnOrEnter,	// INPUT_SELECT,
	kHIDUsage_KeyboardEscape,			// INPUT_CANCEL,
};
UInt32 g_numKeys = sizeof(g_keyMap) / sizeof(g_keyMap[0]);

const WCJoyMap g_joyMapDef[] =
{
	{1, 49, -1}, // INPUT_UP,
	{1, 49,  1}, // INPUT_DOWN,
	{9,  3,  1}, // INPUT_THRUST
	{9,  1,  1}, // INPUT_FIRE,
	{9,  4,  1}, // INPUT_FLIP,
	{9,  2,  1}, // INPUT_SMARTBOMB,
	{9,  6,  1}, // INPUT_HYPER,
	{9,  9,  1}, // INPUT_1PLAYER
	{9, 10,  1}, // INPUT_2PLAYER
	{1, 48,  1}, // INPUT_RIGHT,
	{1, 48, -1}, // INPUT_LEFT,
	{1, 53,  1}, // INPUT_SELECT,
	{1, 50,  1}, // INPUT_CANCEL,
};

const UInt32 g_keyMapDef[] =
{
	kHIDUsage_KeyboardUpArrow,			// INPUT_UP,
	kHIDUsage_KeyboardDownArrow,		// INPUT_DOWN,
	kHIDUsage_KeyboardLeftGUI,			// INPUT_THRUST
	kHIDUsage_KeyboardLeftShift,		// INPUT_FIRE,
	kHIDUsage_KeyboardLeftControl,		// INPUT_FLIP,
	kHIDUsage_KeyboardLeftAlt,			// INPUT_SMARTBOMB,
	kHIDUsage_KeyboardZ,				// INPUT_HYPER,
	kHIDUsage_Keyboard1,				// INPUT_1PLAYER
	kHIDUsage_Keyboard2,				// INPUT_2PLAYER
	kHIDUsage_KeyboardRightArrow,		// INPUT_RIGHT,
	kHIDUsage_KeyboardLeftArrow,		// INPUT_LEFT,
	kHIDUsage_KeyboardReturnOrEnter,	// INPUT_SELECT,
	kHIDUsage_KeyboardEscape,			// INPUT_CANCEL,
};

/*---------------------------------------------------------------------------*/
@implementation WCInputManager
{
	NSMutableDictionary<NSValue *, NSNumber *> *deviceStates;
	NSValue *rawKeyDevice;
	NSValue *rawJoyDevice;
}

@synthesize keyState;
@synthesize hidManager;
@synthesize rawKeyCode;
@synthesize rawJoyCode;

/*---------------------------------------------------------------------------*/
+ (id)inputManager
{
	static WCInputManager *inputManager = nil;
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{ inputManager = [[self alloc] init]; });
	return inputManager;
}

/*---------------------------------------------------------------------------*/
- (void)updateKeyState
{
	// A release or disconnect must not cancel a control held on another device.
	UInt32 combined = 0;
	for(NSValue *device in deviceStates)
		combined |= deviceStates[device].unsignedIntValue;
	keyState = combined;
}

/*---------------------------------------------------------------------------*/
- (void)removeDevice:(NSValue *)device
{
	[deviceStates removeObjectForKey:device];
	if([device isEqual:rawKeyDevice])
	{
		rawKeyDevice = nil;
		rawKeyCode = UINT32_MAX;
	}
	if([device isEqual:rawJoyDevice])
	{
		rawJoyDevice = nil;
		rawJoyCode = (WCJoyMap){0};
	}
	[self updateKeyState];
}

/*---------------------------------------------------------------------------*/
- (void)updateDevice:(NSValue *)device page:(uint32_t)page code:(uint32_t)code state:(long)state
{
	UInt32 previous = deviceStates[device].unsignedIntValue;
	UInt32 buttons = previous;
	if(page == kHIDPage_KeyboardOrKeypad)
	{
		if(code >= 0x04 && code <= 0xe7)
		{
			rawKeyDevice = device;
			rawKeyCode = state ? code : UINT32_MAX;
		}
		for(UInt32 i = 0; i < g_numKeys; ++i)
		{
			if(code == g_keyMap[i])
			{
				if(state)
					buttons |= INPUT_SET_BIT(i);
				else
					buttons &= ~INPUT_SET_BIT(i);
			}
		}
	}
	else if(page == kHIDPage_GenericDesktop || page == kHIDPage_Button)
	{
		if(page == kHIDPage_GenericDesktop && state > -16384 && state < 16384)
			state = 0;
		rawJoyDevice = device;
		rawJoyCode = (WCJoyMap){page, code, state};

		// A reversal can arrive without a neutral sample. Update both directions.
		for(UInt32 i = 0; i < g_numJoyCntrls; ++i)
		{
			WCJoyMap mapping = g_joyMap[i];
			if(page != mapping.page || code != mapping.code)
				continue;
			if((state > 0 && mapping.value > 0) || (state < 0 && mapping.value < 0))
				buttons |= INPUT_SET_BIT(i);
			else
				buttons &= ~INPUT_SET_BIT(i);
		}
	}
	if(buttons != previous)
	{
		deviceStates[device] = @(buttons);
		[self updateKeyState];
	}
}

/*---------------------------------------------------------------------------*/
static void inputDeviceRemoved(void *context, IOReturn result, void *sender, IOHIDDeviceRef device)
{
	WCInputManager *manager = (__bridge WCInputManager *)context;
	[manager removeDevice:[NSValue valueWithPointer:device]];
}

/*---------------------------------------------------------------------------*/
static void inputDeviceAction(void *context, IOReturn result, void *sender, IOHIDValueRef value)
{
	WCInputManager *manager = (__bridge WCInputManager *)context;
	IOHIDElementRef elem = IOHIDValueGetElement(value);
	[manager updateDevice:[NSValue valueWithPointer:IOHIDElementGetDevice(elem)]
					 page:IOHIDElementGetUsagePage(elem)
					 code:IOHIDElementGetUsage(elem)
					state:IOHIDValueGetIntegerValue(value)];
}

/*---------------------------------------------------------------------------*/
- (id)init {
	if (self = [super init])
	{
		deviceStates = [NSMutableDictionary dictionary];
		rawKeyCode = UINT32_MAX;
		hidManager = IOHIDManagerCreate( kCFAllocatorDefault, kIOHIDOptionsTypeNone);
		if(!hidManager)
			return nil;
		
		NSArray *criteria = [NSArray arrayWithObjects:
							 [NSDictionary dictionaryWithObjectsAndKeys:
							  [NSNumber numberWithInt: kHIDPage_GenericDesktop], (NSString*)CFSTR(kIOHIDDeviceUsagePageKey),
							  [NSNumber numberWithInt: kHIDUsage_GD_Keyboard], (NSString*)CFSTR(kIOHIDDeviceUsageKey),
							  nil, nil],
							 [NSDictionary dictionaryWithObjectsAndKeys:
							  [NSNumber numberWithInt: kHIDPage_GenericDesktop], (NSString*)CFSTR(kIOHIDDeviceUsagePageKey),
							  [NSNumber numberWithInt: kHIDUsage_GD_GamePad], (NSString*)CFSTR(kIOHIDDeviceUsageKey),
							  nil, nil],
							 nil];
		
		IOHIDManagerSetDeviceMatchingMultiple(hidManager, (__bridge void*)criteria);
		IOHIDManagerRegisterDeviceRemovalCallback(hidManager, inputDeviceRemoved, (__bridge void*)self);
		IOHIDManagerScheduleWithRunLoop(hidManager, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
		IOHIDManagerOpen(hidManager, kIOHIDOptionsTypeNone);
		IOHIDManagerRegisterInputValueCallback(hidManager, inputDeviceAction, (__bridge void*)self);
	}
	return self;
}

- (void)dealloc
{
	if(hidManager)
	{
		IOHIDManagerUnscheduleFromRunLoop(hidManager, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
		IOHIDManagerClose(hidManager, kIOHIDOptionsTypeNone);
		CFRelease(hidManager);
	}
}

@end

