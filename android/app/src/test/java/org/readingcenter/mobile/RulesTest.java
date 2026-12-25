package org.readingcenter.mobile;
import org.junit.Test;
import static org.junit.Assert.*;
public class RulesTest{
 @Test public void mobilePair(){assertTrue(Rules.mobileName("CodexReader-0123456789abcdef0123456789abcdef.zip"));assertFalse(Rules.mobileName("CodexReader-1.zip"));assertFalse(Rules.mobileName("other.zip"));}
 @Test public void pairing(){assertFalse(Rules.paired("",""));assertFalse(Rules.paired("a","b"));assertTrue(Rules.paired("a","a"));}
 @Test public void path(){assertFalse(Rules.valid("../book"));assertTrue(Rules.valid("02111111-aaaa-aaaa-aaaa-aaaaaaaaaaaa"));}
 @Test public void replay(){assertFalse(Rules.newer("2025","2025"));assertTrue(Rules.newer("2026","2025"));}
}
