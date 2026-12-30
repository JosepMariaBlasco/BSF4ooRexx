#!/usr/bin/env rexx
/* ------------------------------------------------------------------------ */
/* testMacLibrary.rex: does ooRexx find BSF4ooRexx850's library on macOS?   */
/*                                                                          */
/* usage: rexx testMacLibrary.rex               after installing             */
/*        rexx testMacLibrary.rex uninstalled   after uninstalling          */
/*                                                                          */
/* Tests the links that setupBSF.rex makes, and loads BSF4ooRexx850 with a  */
/* new "rexx" that gets no help from DYLD_LIBRARY_PATH and the like.        */
/* Changes nothing; needs no administrator rights. Ends with 0 if all       */
/* checks are right, with 1 otherwise.                                      */
/* ------------------------------------------------------------------------ */
parse arg what .
uninstalled = (what~lower = "uninstalled")

parse source system .
if system~upper~left(1) \= "D", system~upper~left(3) \= "MAC" then do
   say "This test is for macOS only."
   exit 1
end

.local~wrong = 0
library = "libBSF4ooRexx850.dylib"
home    = value("BSF4OOREXX_HOME", , "ENVIRONMENT")
if home = "" then home = "/opt/BSF4ooRexx850"

parse version version
say "macOS        " firstLine("sw_vers -productVersion")"," firstLine("uname -m")
say "ooRexx       " version
say "its libraries" .rexxInfo~libraryPath
say "BSF4ooRexx850" home
say

-- since 5.3 ooRexx looks into /usr/local/lib itself: no link in its own folder needed
since53 = (.rexxInfo~majorVersion * 100 + .rexxInfo~release >= 503)

do folder over .array~of("/usr/local/lib", .rexxInfo~libraryPath)
   link = folder"/"library
   if uninstalled then call check link "is gone", \exists(link)
   else if since53, folder \= "/usr/local/lib", \exists(link) then
      say "note: " link "does not exist, not needed since ooRexx 5.3"
   else do
      call check link "exists", exists(link)
      if firstLine('readlink "'link'"') \= "" then,
         call check "   and points to an existing file", SysFileExists(link)
   end
end

if \uninstalled then do
   program = SysTempFileName("/tmp/testMac????.rex")
   s = .stream~new(program)
   s~open("write replace")
   s~lineOut('say .bsf~new("java.lang.String", "Hello from Java")~toString')
   s~lineOut('::requires "BSF.CLS"')
   s~close
   -- the jar and BSF.CLS are found also in a terminal opened before installing
   command = 'env -u DYLD_LIBRARY_PATH -u DYLD_FALLBACK_LIBRARY_PATH',
             'CLASSPATH="'home'/lib/*:$CLASSPATH" PATH="$PATH:'home'"',
             '"'.rexxInfo~executable'" "'program'" 2>&1'
   answer = .array~new
   address system command with output using (answer)
   call SysFileDelete program
   call check "BSF4ooRexx850 loads and talks to Java", answer~hasItem("Hello from Java")
   if \answer~hasItem("Hello from Java") then
      do line over answer
         say "     " line
      end
end

say
if .wrong = 0 then say "All checks are right."
else say .wrong "check(s) went wrong."
exit (.wrong > 0)


/** Is there such a file or link (also a link that points nowhere)? */
::routine exists
  use arg file
  return firstLine('ls -d "'file'" 2>/dev/null') \= ""


/** Shows one check and counts the wrong ones. */
::routine check
  use arg text, right
  if right then say "right:" text
  else do
     say "WRONG:" text
     .local~wrong = .wrong + 1
  end


/** The first line a command writes, "" if it writes nothing. */
::routine firstLine
  use arg command
  lines = .array~new
  address system command with output using (lines)
  if lines~items = 0 then return ""
  return lines[1]
