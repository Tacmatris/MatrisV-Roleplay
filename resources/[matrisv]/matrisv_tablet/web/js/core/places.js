/* Feste Orte der Karte. Eigene Orte trägst du in config/config.lua unter Config.Places ein. */
T.places = { shop: ['Läden', 'shopping-cart', '#2f7a45'], garage: ['Garagen', 'garage', '#2867a8'], job: ['Jobs und Behörden', 'briefcase', '#5a57b0'], bank: ['Banken', 'bank', '#8a6410'], fuel: ['Tanken und Laden', 'gas-pump', '#b34f14'], event: ['Events', 'star', '#b0306f'], jam: ['Verkehr', 'warning', '#c62832'] };
T.basePlaces = [
  ['shop', '24/7 Strawberry', 25, -1347], ['shop', '24/7 Vinewood', 374, 326], ['shop', 'LTD Mirror Park', 1163, -323], ['shop', 'LTD Grove Street', -48, -1757], ['shop', '24/7 Sandy Shores', 1961, 3740], ['shop', '24/7 Paleto', 1729, 6414], ['shop', "Rob's Liquor Vespucci", -1222, -906], ['shop', 'Ammu-Nation Downtown', 22, -1107], ['shop', 'Juwelier Vangelico', -630, -236],
  ['garage', 'Legion Garage', 215, -810], ['garage', 'Alta Garage', 273, -343], ['garage', 'Garage Vespucci', -1184, -1509], ['garage', 'Garage Sandy Shores', 1737, 3710], ['garage', 'Garage Paleto', 105, 6613], ['garage', 'Abschlepphof', 409, -1623],
  ['job', 'Mission Row Police', 441, -982], ['job', 'Pillbox Medical Center', 298, -584], ['job', "Benny's Werkstatt", -212, -1324], ['job', 'Weazel News', -590, -930], ['job', 'Rathaus', -545, -204], ['job', 'Los Santos Customs', -354, -125], ['job', 'Sheriff Sandy Shores', 1853, 3689], ['job', 'Sheriff Paleto Bay', -440, 6020],
  ['bank', 'Pacific Standard Bank', 241, 225], ['bank', 'Fleeca Legion Square', 149, -1040], ['bank', 'Blaine County Savings', -112, 6470],
  ['fuel', 'Tankstelle Strawberry', 265, -1261], ['fuel', 'Tankstelle Route 68', 1208, 2660], ['fuel', 'Tankstelle Paleto', 180, 6602], ['fuel', 'Ladestation Legion', 200, -1010],
];
// Alles, was die Karte zeigt: feste Orte, dazu Events und Verkehrsmeldungen vom Server
T.mapPlaces = () => [
  ...(T.config.places?.length ? T.config.places : T.basePlaces).filter(p => T.places[p[0]]).map(([cat, name, x, y], i) => ({ id: 'p' + i, cat, name, x, y })),
  ...T.data.events.map(e => ({ id: 'e' + e.id, cat: 'event', name: e.title, x: e.x, y: e.y })), ...T.data.traffic.jams.map(j => ({ id: 'j' + j.id, cat: 'jam', name: `${j.state}: ${j.road}`, x: j.x, y: j.y })),
];
