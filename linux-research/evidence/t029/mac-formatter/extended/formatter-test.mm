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

    // ---- round-2 extra cases ----
    NSPasteboard* pb = [NSPasteboard pasteboardWithUniqueName];
    #define PASTE(editor, s) do { [pb clearContents]; [pb setString:(s) forType:NSPasteboardTypeString]; [(NSTextView*)(editor) readSelectionFromPasteboard:pb type:NSPasteboardTypeString]; } while (0)

    NSTextField* p = MakeField(window, @"10.00 kHz", digits, 16);
    NSText* ep = [p currentEditor];
    [ep setSelectedRange:NSMakeRange(2, 0)];
    PASTE(ep, @"12");
    Expect("x pasteboard paste of digits in the middle", p, @"1012.00 kHz");
    [ep setSelectedRange:NSMakeRange(2, 0)];
    PASTE(ep, @"3k");
    Expect("x pasteboard paste with a letter in the middle rejected", p, @"1012.00 kHz");
    [ep setSelectedRange:NSMakeRange(5, 0)];
    [(NSTextView*)ep deleteForward:nil];
    Expect("x forward delete", p, @"1012.0 kHz");
    [ep setSelectedRange:NSMakeRange(5, 1)];
    [ep insertText:@"125"];
    Expect("x replace selection with a longer valid string", p, @"1012.125 kHz");
    [ep setSelectedRange:NSMakeRange(9, 0)];
    [ep insertText:@"k"];
    Expect("x letter equal to its neighbour rejected (diff ambiguity)", p, @"1012.125 kHz");
    [ep setSelectedRange:NSMakeRange(3, 0)];
    [ep insertText:@"2"];
    Expect("x digit equal to its neighbour accepted", p, @"10122.125 kHz");
    [ep setSelectedRange:NSMakeRange(0, 0)];
    [ep insertText:@"\U0001F600"];
    Expect("x surrogate pair rejected for numeric", p, @"10122.125 kHz");

    // Text over the limit (9 > 7): replacements that do not grow are allowed, growth is not.
    NSTextField* q = MakeField(window, @"10.00 kHz", digits, 7);
    NSText* eq = [q currentEditor];
    [eq setSelectedRange:NSMakeRange(3, 2)];
    [eq insertText:@"25"];
    Expect("x same-length replacement over the limit", q, @"10.25 kHz");
    [eq setSelectedRange:NSMakeRange(3, 2)];
    [eq insertText:@"255"];
    Expect("x growing replacement over the limit rejected", q, @"10.25 kHz");
    [eq setSelectedRange:NSMakeRange(3, 2)];
    [eq insertText:@"5"];
    Expect("x shrinking replacement over the limit", q, @"10.5 kHz");

    // Exactly at the limit.
    NSTextField* r = MakeField(window, @"1234567", digits, 7);
    NSText* er = [r currentEditor];
    [er setSelectedRange:NSMakeRange(3, 1)];
    [er insertText:@"9"];
    Expect("x at the limit: replace one char", r, @"1239567");
    [er setSelectedRange:NSMakeRange(7, 0)];
    [er insertText:@"8"];
    Expect("x at the limit: append rejected", r, @"1239567");
    [er setSelectedRange:NSMakeRange(7, 0)];
    [er deleteBackward:nil];
    [er insertText:@"8"];
    Expect("x at the limit: backspace then type", r, @"1239568");

    // Parsing param: any character, including non-BMP and marked (IME) text.
    NSTextField* u = MakeField(window, @"250 ms", nil, 32);
    NSText* eu = [u currentEditor];
    [eu setSelectedRange:NSMakeRange(4, 1)];
    [eu insertText:@"µ"];
    Expect("x parsing param: micro sign", u, @"250 µs");
    [(NSTextView*)eu setMarkedText:@"か" selectedRange:NSMakeRange(1, 0)];
    [eu insertText:@"か"];
    Expect("x parsing param: IME marked then committed", u, @"250 µかs");
    [eu selectAll:nil];
    PASTE(eu, @"1.06 kHz");
    Expect("x parsing param: pasteboard paste over all", u, @"1.06 kHz");

    // Undo / redo of an accepted insertion in a numeric field.
    NSTextField* w = MakeField(window, @"10.00 kHz", digits, 16);
    NSTextView* ew = (NSTextView*)[w currentEditor];
    [ew setAllowsUndo:YES];
    [ew setSelectedRange:NSMakeRange(2, 0)];
    [ew insertText:@"5"];
    [ew breakUndoCoalescing];
    [[ew undoManager] undo];
    Expect("x undo of an insertion", w, @"10.00 kHz");
    [[ew undoManager] redo];
    Expect("x redo of an insertion", w, @"105.00 kHz");
  }
  printf("RESULT: %s\n", gFails ? "FAIL" : "PASS");
  return gFails ? 1 : 0;
}
