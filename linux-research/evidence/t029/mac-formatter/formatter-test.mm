// Appended after the formatter's verbatim source by build-and-run.sh.
static int gFails = 0;

static NSTextField* MakeField(NSWindow* window, NSString* text, NSString* allowed, int maxLength)
{
  NSTextField* field = [[NSTextField alloc] initWithFrame:NSMakeRect(10, 10, 200, 24)];
  TestFormatter* formatter = [[[TestFormatter alloc] init] autorelease];
  [formatter setMaximumLength:maxLength];
  if (allowed)
  {
    NSMutableCharacterSet* set = [[NSMutableCharacterSet alloc] init];
    [set addCharactersInString:allowed];
    [formatter setAcceptableCharacterSet:set];
    [set release];
  }
  [field setFormatter:formatter];
  [field setStringValue:text];
  [[window contentView] addSubview:field];
  [window makeFirstResponder:field];
  return field;
}

static void Expect(const char* name, NSTextField* field, NSString* expected)
{
  NSString* got = [[field currentEditor] string] ?: [field stringValue];
  const bool ok = [got isEqualToString:expected];
  printf("%s %s: got '%s' expected '%s'\n", ok ? "ok  " : "FAIL", name, [got UTF8String], [expected UTF8String]);
  gFails += !ok;
}

int main()
{
  @autoreleasepool
  {
    [NSApplication sharedApplication];
    NSWindow* window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 300, 100) styleMask:NSWindowStyleMaskBorderless
                                                     backing:NSBackingStoreBuffered defer:NO];
    NSString* digits = @"0123456789.-+";

    // Display text with units, numeric-only param (the S-1 case), default length 7.
    NSTextField* f = MakeField(window, @"10.00 kHz", digits, 7);
    NSText* ed = [f currentEditor];
    [ed setSelectedRange:NSMakeRange(9, 0)];
    [ed deleteBackward:nil];
    Expect("backspace in '10.00 kHz' (was rejected)", f, @"10.00 kH");
    [ed setSelectedRange:NSMakeRange(2, 0)];
    [ed insertText:@"5"];
    Expect("growth of a text already past the length limit rejected", f, @"10.00 kH");

    // The same text with room to grow: only the inserted character is checked, not the units around it.
    NSTextField* h = MakeField(window, @"10.00 kHz", digits, 16);
    NSText* edh = [h currentEditor];
    [edh setSelectedRange:NSMakeRange(2, 0)];
    [edh insertText:@"5"];
    Expect("digit typed inside units text", h, @"105.00 kHz");
    [edh insertText:@"x"];
    Expect("letter rejected for a numeric param", h, @"105.00 kHz");
    [window makeFirstResponder:f];
    [ed selectAll:nil];
    [ed insertText:@"7"];
    Expect("typing over the whole selection", f, @"7");
    [ed insertText:@"1234567"];
    Expect("growth past the length limit rejected", f, @"7");
    [ed insertText:@"123456"];
    Expect("up to the length limit", f, @"7123456");

    // Paste of a mixed string into a numeric field: rejected as a whole.
    [ed selectAll:nil];
    [ed insertText:@"1.5 Hz"];
    Expect("paste with letters rejected", f, @"7123456");

    // A param that parses text: no character set, length PARSED_TEXT_ENTRY_LEN.
    NSTextField* g = MakeField(window, @"10.00 kHz", nil, 32);
    NSText* ed2 = [g currentEditor];
    [ed2 selectAll:nil];
    [ed2 insertText:@"1.06 kHz"];
    Expect("units typed for a parsing param", g, @"1.06 kHz");
  }
  printf("RESULT: %s\n", gFails ? "FAIL" : "PASS");
  return gFails ? 1 : 0;
}
