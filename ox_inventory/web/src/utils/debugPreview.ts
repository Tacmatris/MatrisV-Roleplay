// Browser preview data (only used by `bun run start`, never in game).
import { debugData } from './debugData';

const items: Record<string, any> = {
  money: { label: 'Dollar', category: 'currency', currency: true, stack: true },
  gold: { label: 'Gold', category: 'currency', currency: true, stack: true },
  consumable_canned_beans: { label: 'Gebackene Bohnen (Dose)', category: 'food', description: 'Bohnen in Tomatensoße. Macht satt, wärmt den Bauch und ist überall zu haben.' },
  consumable_coffee: { label: 'Kaffee', category: 'drink', description: 'Schwarzer Kaffee, stark genug, um einen Maultiertreiber wachzuhalten.' },
  consumable_whiskey: { label: 'Whiskey', category: 'alcohol' },
  tonic_health_cure: { label: 'Heiltrank', category: 'medicine' },
  WEAPON_REVOLVER_CATTLEMAN: { label: 'Cattleman-Revolver', category: 'weapon', ammoName: 'ammo_revolver', description: 'Der verlässliche Sechsschüsser des Viehtreibers.' },
  ammo_revolver: { label: 'Revolvermunition', category: 'ammo' },
  pelt_wolf_perfect: { label: 'Wolfsfell (makellos)', category: 'pelt' },
  herb_wild_mint: { label: 'Wilde Minze', category: 'herb' },
  kit_pocket_watch: { label: 'Taschenuhr', category: 'tool' },
  document_letter: { label: 'Brief', category: 'document' },
  horse_oats: { label: 'Hafer', category: 'horse' },
  valuable_gold_nugget: { label: 'Goldnugget', category: 'valuable' },
  fish_northern_pike: { label: 'Hecht', category: 'fish' },
  consumable_cigar: { label: 'Zigarre', category: 'tobacco' },
  provision_rope: { label: 'Seil', category: 'material' },
  WEAPON_MELEE_KNIFE: { label: 'Jagdmesser', category: 'melee' },
};

const locale: Record<string, string> = {
  ui_use: 'Benutzen',
  ui_give: 'Geben',
  ui_close: 'Schließen',
  ui_amount: 'Menge',
  ui_weight: 'Gewicht',
  ui_search: 'Suchen …',
  ui_all: 'Alles',
  ui_durability: 'Zustand',
  ui_ammo: 'Munition',
  ui_serial: 'Seriennummer',
  ammo_type: 'Munitionsart',
  ui_usefulcontrols: 'Handgriffe',
  ui_category_currency: 'Geld',
  ui_category_food: 'Proviant',
  ui_category_drink: 'Getränke',
  ui_category_weapon: 'Schusswaffen',
  ui_category_pelt: 'Felle',
  ui_number_locale: 'de-DE',
  $: '$',
};

for (const name in items) items[name].name = name;

const slot = (slot: number, name: string, count: number, weight: number, metadata?: Record<string, any>) => ({
  slot,
  name,
  count,
  weight,
  metadata,
});

debugData([
  { action: 'init', data: { locale, items, imagepath: 'images', leftInventory: undefined as any } },
]);

debugData(
  [
    {
      action: 'setupInventory',
      data: {
        leftInventory: {
          id: 'player',
          type: 'player',
          slots: 40,
          label: 'Eliza Hartmann',
          weight: 8450,
          maxWeight: 35000,
          items: [
            slot(1, 'WEAPON_REVOLVER_CATTLEMAN', 1, 1172, { ammo: 6, durability: 82, serial: '418276HRT', registered: 'Eliza Hartmann' }),
            slot(2, 'WEAPON_MELEE_KNIFE', 1, 300, { durability: 64 }),
            slot(3, 'tonic_health_cure', 3, 600),
            slot(4, 'consumable_canned_beans', 2, 900),
            slot(5, 'consumable_coffee', 1, 250),
            slot(6, 'money', 4275, 0),
            slot(7, 'gold', 150, 0),
            slot(8, 'ammo_revolver', 36, 432),
            slot(9, 'pelt_wolf_perfect', 1, 3000),
            slot(10, 'herb_wild_mint', 6, 180),
            slot(11, 'kit_pocket_watch', 1, 120),
            slot(12, 'document_letter', 1, 20, { label: 'Brief an Mrs. Callahan', description: 'Versiegelt, mit Wachs aus Strawberry.' }),
            slot(13, 'horse_oats', 2, 1600),
            slot(14, 'valuable_gold_nugget', 3, 90),
            slot(15, 'fish_northern_pike', 1, 4000, { durability: 40 }),
            slot(16, 'consumable_cigar', 4, 120),
          ],
        },
        rightInventory: {
          id: 'shop',
          type: 'shop',
          slots: 8,
          label: 'Gemischtwarenladen',
          items: [
            { slot: 1, name: 'consumable_canned_beans', weight: 450, price: 50 },
            { slot: 2, name: 'consumable_coffee', weight: 250, price: 75 },
            { slot: 3, name: 'consumable_whiskey', weight: 700, price: 150 },
            { slot: 4, name: 'tonic_health_cure', weight: 200, price: 300 },
            { slot: 5, name: 'provision_rope', weight: 800, price: 150 },
            { slot: 6, name: 'horse_oats', weight: 800, price: 75 },
            { slot: 7, name: 'ammo_revolver', weight: 12, price: 8 },
            { slot: 8, name: 'valuable_gold_nugget', weight: 30, price: 25, currency: 'gold' },
          ],
        },
      },
    },
  ],
  1300
);
