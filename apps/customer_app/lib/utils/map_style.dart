/// A quiet, light, black-and-white Google Maps style (the Bolt / Uber look):
/// white streets on soft grey, no shop or transit icons, so the rider and the
/// pins are the only things that stand out.
const erundzMapStyle = '''
[
  {"elementType":"geometry","stylers":[{"color":"#ececef"}]},
  {"elementType":"labels.icon","stylers":[{"visibility":"off"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#6b6b73"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#f6f6f8"}]},
  {"featureType":"administrative","elementType":"geometry","stylers":[{"visibility":"off"}]},
  {"featureType":"landscape.man_made","elementType":"geometry","stylers":[{"color":"#e6e6ea"}]},
  {"featureType":"poi","stylers":[{"visibility":"off"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"visibility":"on"},{"color":"#dbe3da"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#ffffff"}]},
  {"featureType":"road.arterial","elementType":"labels.text.fill","stylers":[{"color":"#75757d"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#d3d3d9"}]},
  {"featureType":"road.local","elementType":"labels.text.fill","stylers":[{"color":"#9a9aa2"}]},
  {"featureType":"transit","stylers":[{"visibility":"off"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#cdd5dc"}]}
]
''';
