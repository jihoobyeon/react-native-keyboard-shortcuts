#import "KeyboardShortcuts.h"
#import <AppKit/AppKit.h>
#import <React/RCTLog.h>

// 파일 상단 (@implementation 위)
static NSDictionary<NSString *, NSNumber *> *KeyCodeTable(void)
{
	static NSDictionary *table;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		// ANSI 배열 기준 물리 키 코드
		table = @{
			@"a": @0,  @"s": @1,  @"d": @2,  @"f": @3,  @"h": @4,  @"g": @5,
			@"z": @6,  @"x": @7,  @"c": @8,  @"v": @9,  @"b": @11, @"q": @12,
			@"w": @13, @"e": @14, @"r": @15, @"y": @16, @"t": @17, @"1": @18,
			@"2": @19, @"3": @20, @"4": @21, @"6": @22, @"5": @23, @"=": @24,
			@"9": @25, @"7": @26, @"-": @27, @"8": @28, @"0": @29, @"]": @30,
			@"o": @31, @"u": @32, @"[": @33, @"i": @34, @"p": @35, @"l": @37,
			@"j": @38, @"'": @39, @"k": @40, @";": @41, @"\\": @42, @",": @43,
			@"/": @44, @"n": @45, @"m": @46, @".": @47, @"tab": @48
		};
	});
	return table;
}

@implementation KeyboardShortcuts {
	NSMutableDictionary<NSNumber *, id> *_monitors;
	NSInteger _nextShortcutId;
}

- (instancetype)init
{
	self = [super init];

	if (self) {
		_monitors = [NSMutableDictionary dictionary];
		_nextShortcutId = 1;
	}

	return self;
}

- (NSNumber *)addShortcutOnMain:(NSArray *)keys
{
	__block NSEventModifierFlags requiredModifiers = 0;
	__block NSString *requiredKey = nil;
	NSString *key = [requiredKey copy];
	
	NSNumber *codeNumber = KeyCodeTable()[requiredKey];
	BOOL hasKeyCode = (codeNumber != nil);
	unsigned short requiredKeyCode = hasKeyCode ? codeNumber.unsignedShortValue : 0;

	for (id key in keys) {
		if (![key isKindOfClass:[NSString class]])
			continue;

		NSString *value = (NSString *)key;

		if ([value isEqualToString:@"command"]) {
			requiredModifiers |= NSEventModifierFlagCommand;
		}
		else if ([value isEqualToString:@"control"]) {
			requiredModifiers |= NSEventModifierFlagControl;
		}
		else if ([value isEqualToString:@"option"]) {
			requiredModifiers |= NSEventModifierFlagOption;
		}
		else if ([value isEqualToString:@"shift"]) {
			requiredModifiers |= NSEventModifierFlagShift;
		}
		else if ([value isEqualToString:@"tab"]) {
			requiredKey = @"tab";
		}
		else { // real keys
			requiredKey = value.lowercaseString;
		}
	}

	if (!requiredKey) {
		RCTLogError(@"Keyboard shortcut must contain a non-modifier key.");
		return @(-1);
	}

	NSNumber *shortcutId = @(_nextShortcutId++);

	// compare with Command / Control / Option / Shift
	NSEventModifierFlags modifierMask =
		NSEventModifierFlagCommand |
		NSEventModifierFlagControl |
		NSEventModifierFlagOption |
		NSEventModifierFlagShift;

	__weak KeyboardShortcuts *weakSelf = self;

	id monitor =
		[NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown
		                                     handler:^NSEvent *(NSEvent *event) {

		KeyboardShortcuts *strongSelf = weakSelf;

		if (!strongSelf)
			return event;

		if (event.isARepeat)
			return event;

		NSEventModifierFlags modifiers =
			event.modifierFlags & modifierMask;

		if (modifiers != requiredModifiers)
			return event;

		BOOL keyMatches;
		if ([requiredKey isEqualToString:@"tab"]) {
			keyMatches = (event.keyCode == 48);
		} else {
			NSString *chars = event.charactersIgnoringModifiers.lowercaseString;
			if (chars.length == 1 && [chars characterAtIndex:0] < 128)
				keyMatches = [chars isEqualToString:requiredKey];       // 영문 등: 문자로 비교
			else
				keyMatches = hasKeyCode && event.keyCode == requiredKeyCode; // 한글 등: 물리 키로 비교
		}

		if (!keyMatches)
			return event;

		[strongSelf emitOnShortcut:@{
			@"id": shortcutId
		}];

		// consume original key event.
		return nil;
	}];

	if (monitor) {
		_monitors[shortcutId] = monitor;
	}
	else {
		return @(-1);
	}

	return shortcutId;
}

- (NSNumber *)addShortcut:(NSArray *)keys
{
	__block NSNumber *result = @(-1);
	if ([NSThread isMainThread]) {
		result = [self addShortcutOnMain:keys];
	} else {
		dispatch_sync(dispatch_get_main_queue(), ^{
			result = [self addShortcutOnMain:keys];
		});
	}
	return result;
}

- (void)removeShortcut:(double)idx
{
	NSNumber *shortcutId = @(idx);
	id monitor = _monitors[shortcutId];

	if (!monitor) return;

	[NSEvent removeMonitor:monitor];
	[_monitors removeObjectForKey:shortcutId];
}

- (void)dealloc
{
	for (id monitor in _monitors.allValues) {
		[NSEvent removeMonitor:monitor];
	}
}

- (facebook::react::ModuleConstants<JS::NativeKeyboardShortcuts::Constants::Builder>)constantsToExport
{
	return facebook::react::typedConstants<JS::NativeKeyboardShortcuts::Constants::Builder>({
		.Shift = @"shift",
		.Control = @"control",
		.Alt = @"option",
		.Command = @"command",
		.Tab = @"tab"
	});
}

- (facebook::react::ModuleConstants<JS::NativeKeyboardShortcuts::Constants::Builder>)getConstants
{
	return [self constantsToExport];
}

- (std::shared_ptr<facebook::react::TurboModule>)getTurboModule:
    (const facebook::react::ObjCTurboModule::InitParams &)params
{
    return std::make_shared<facebook::react::NativeKeyboardShortcutsSpecJSI>(params);
}

+ (NSString *)moduleName
{
  return @"KeyboardShortcuts";
}

@end
