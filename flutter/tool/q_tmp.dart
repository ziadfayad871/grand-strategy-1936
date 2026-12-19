import 'dart:io';
import 'package:imperium/src/map/map_format.dart';
import 'package:imperium/src/map/province_map.dart';
void main(){
  final m = MapFormat.read(File('../data/provinces/world-aoc.gsmap').readAsBytesSync());
  final unclaimed = m.nations.indexWhere((n)=>n.name=='Unclaimed');
  print('nations ${m.nations.length} unclaimedIdx $unclaimed');
  var c=0;
  for (final p in m.provinces){
    if (p.nationId==unclaimed){ c++; if(c<25) print('${p.id} ${p.name} area ${p.areaDeg2.toStringAsFixed(4)} rings ${p.ringStart.length}'); }
  }
  print('unclaimed provinces: $c');
  // smallest provinces overall
  final s = [...m.provinces]..sort((a,b)=>a.areaDeg2.compareTo(b.areaDeg2));
  for (final p in s.take(15)) print('small ${p.name.isEmpty?"(none)":p.name} area ${p.areaDeg2.toStringAsFixed(4)} nation ${m.nations[p.nationId].name} rings ${p.ringStart.length}');
}
