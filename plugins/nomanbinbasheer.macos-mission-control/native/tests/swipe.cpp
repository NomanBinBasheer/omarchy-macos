#include "../Hotkey.hpp"
#include "../Swipe.hpp"
#include <cstdio>
static int bad = 0, n = 0;
#define OK(x) do { ++n; if (!(x)) { ++bad; std::printf("FAIL %s:%d %s\n", __FILE__, __LINE__, #x); } } while (0)
int main() {
    { CSwipe s; s.setFingers(3); // closed: hands off everything
      OK(!s.begin(3, 100).claim); auto u = s.update(0, -40, 1); OK(!u.claim && !u.message); s.update(3, -2.5, 2); OK(s.travelled() == -42.5); auto e = s.end(false, 2); OK(!e.claim && !e.message); }
    { CSwipe s; s.setFingers(3); s.setOpen(true, 100); // open: down is claimed and streamed
      OK(s.begin(3, 200).claim); auto a = s.update(0, 3, 1); OK(a.claim && !a.message);
      auto b = s.update(1, 5, 2); OK(b.claim && b.message == "begin,v");
      OK(s.update(0, 12.5, 3).message == "update,-20.500,3"); OK(s.update(0, -4, 4).message == "update,4.000,4");
      OK(s.update(0, 0, 5).message == "update,0.000,5");
      auto e = s.end(false, 9); OK(e.claim && e.message == "end,0,9"); OK(!s.end(false, 10).claim); }
    { CSwipe s; s.setFingers(3); s.setOpen(true, 0); // sideways: its own kind, and stays that
      s.begin(3, 1); OK(s.update(20, 2, 1).message == "begin,h"); OK(s.update(5, 90, 2).message == "update,25.000,2"); OK(s.update(-7, 0, 3).message == "update,-7.000,3"); OK(s.end(false, 3).message == "end,0,3"); }
    { CSwipe s; s.setFingers(3); s.setOpen(true, 0); // a tap that never moved says nothing
      s.begin(3, 1); s.update(1, 1, 1); auto e = s.end(false, 2); OK(e.claim && !e.message); }
    { CSwipe s; s.setFingers(3); s.setOpen(true, 0); // other finger counts pass
      OK(!s.begin(4, 1).claim); OK(!s.update(0, 50, 1).claim); }
    { CSwipe s; s.setOpen(true, 0); OK(!s.begin(0, 1).claim); OK(!s.begin(3, 1).claim); } // nothing bound
    { CSwipe s; s.setFingers(3); s.setOpen(true, 1000); // lease: a dead shell gives swipes back
      OK(s.begin(3, 5999).claim); s.end(false, 1); OK(!s.begin(3, 6000).claim); s.setOpen(true, 6000); OK(s.begin(3, 7000).claim); }
    { CSwipe s; s.setFingers(3); s.setOpen(true, 0); // closing mid-swipe still finishes that swipe
      s.begin(3, 1); s.update(0, 10, 1); s.setOpen(false, 2); OK(s.update(0, 10, 2).message == "update,-20.000,2"); OK(s.end(true, 3).message == "end,1,3"); OK(!s.begin(3, 4).claim); }
    OK(moveSlot("Move window to workspace 4") == 4); OK(moveSlot("Move window silently to workspace 1") == 1); OK(moveSlot("Move window to workspace 10") == 10);
    for (auto s : {"", "Move window to workspace ", "Move window to workspace 0", "Move window to workspace 11", "Move window to workspace 4 ", "Switch to workspace 4", "Move window to scratchpad", "Move window silently", "Move workspace to left monitor"}) OK(!moveSlot(s));
    std::printf("%d checks, %d failed\n", n, bad);
    return bad != 0;
}
