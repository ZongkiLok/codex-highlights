package org.readingcenter.mobile;
final class Rules {
 static boolean mobileName(String s){return s.matches("CodexReader-[0-9a-f]{32}[.]zip");}
 static boolean valid(String id){return id.matches("[0-9a-f-]{36}|wx-[a-f0-9]{64}");}
 static boolean newer(String a,String b){return a.compareTo(b)>0;}
 static boolean paired(String id,String other){return !id.isEmpty()&&id.equals(other);}
}
