// Actividades que el OPC muestra a la pareja (precio agencia vs. precio con Welcome).
// n/p = adulto (agencia / con nosotros), nk/pk = niño. video = enlace al video de la actividad.
// Edita aquí precios y videos; se usan en app/opc.html y app/pareja.html.
const BRAND = { hotel: 'All Inclusive Collection by Hyatt', leisure: 250, minAge: 28, durMin: 90, cutoffHour: 20 };
const ACTS = [
  { id:'cat', es:'Catamarán a Isla Mujeres', en:'Catamaran to Isla Mujeres',
    des:'Tour de snorkel, beach club, todo incluido con barra libre, una hora y de regreso.',
    den:'Snorkel tour, beach club, all-inclusive with open bar, one hour there and back.',
    n:120, p:60, nk:75, pk:50, g1:'#0E7490', g2:'#1D4ED8', video:'https://youtube.com/shorts/icZjiQ-rt20' },
  { id:'dol', es:'Nado con delfines', en:'Swim with dolphins',
    des:'Un encuentro que no se olvida.', den:'A once-in-a-lifetime encounter.',
    n:110, p:60, nk:110, pk:60, g1:'#0F9488', g2:'#0E7490', video:'https://youtube.com/shorts/qROJAir-bQU' },
  { id:'xca', es:'Parque Xcaret', en:'Xcaret Park',
    des:'Transportación, entrada y comida buffet todo incluido dentro del parque.',
    den:'Transportation, entrance and an all-inclusive buffet lunch inside the park.',
    n:215, p:180, nk:152, pk:140, g1:'#15803D', g2:'#0F9488', video:'https://youtube.com/shorts/wNfMVRAXnWs' },
  { id:'chi', es:'Tour a Chichén Itzá', en:'Chichén Itzá tour',
    des:'Transportación redonda, visita guiada a la maravilla del mundo, comida y parada en un cenote.',
    den:'Round-trip transportation, guided visit to the wonder of the world, lunch and a cenote stop.',
    n:165, p:100, nk:124, pk:75, g1:'#B45309', g2:'#9B3FA6', video:'https://youtube.com/shorts/so0laVzHKzY' },
  { id:'pir', es:'Cena pirata', en:'Pirate night dinner',
    des:'Cena y espectáculo pirata, menú mar y tierra. Niños de 2 a 11 años cenan gratis.',
    den:'Dinner and pirate show, surf and turf menu. Children 2 to 11 eat free.',
    n:120, p:80, g1:'#4338CA', g2:'#9B3FA6', video:'https://youtube.com/shorts/Oq4Vn8matUk' }
];
