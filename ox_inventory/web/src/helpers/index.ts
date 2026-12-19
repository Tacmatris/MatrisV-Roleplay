import { Inventory, InventoryType, ItemData, Slot, SlotWithItem, State } from '../typings';
import { isEqual } from 'lodash-es';
import { store } from '../store';
import { Items } from '../store/items';
import { imagepath } from '../store/imagepath';
import { fetchNui } from '../utils/fetchNui';
import { Locale } from '../store/locale';

export const canPurchaseItem = (item: Slot, inventory: { type: Inventory['type']; groups: Inventory['groups'] }) => {
  if (inventory.type !== 'shop' || !isSlotWithItem(item)) return true;

  if (item.count !== undefined && item.count === 0) return false;

  if (item.grade === undefined || !inventory.groups) return true;

  const leftInventory = store.getState().inventory.leftInventory;

  // Shop requires groups but player has none
  if (!leftInventory.groups) return false;

  const reqGroups = Object.keys(inventory.groups);

  if (Array.isArray(item.grade)) {
    for (let i = 0; i < reqGroups.length; i++) {
      const reqGroup = reqGroups[i];

      if (leftInventory.groups[reqGroup] !== undefined) {
        const playerGrade = leftInventory.groups[reqGroup];
        for (let j = 0; j < item.grade.length; j++) {
          const reqGrade = item.grade[j];

          if (playerGrade === reqGrade) return true;
        }
      }
    }

    return false;
  } else {
    for (let i = 0; i < reqGroups.length; i++) {
      const reqGroup = reqGroups[i];
      if (leftInventory.groups[reqGroup] !== undefined) {
        const playerGrade = leftInventory.groups[reqGroup];

        if (playerGrade >= item.grade) return true;
      }
    }

    return false;
  }
};

export const canCraftItem = (item: Slot, inventoryType: string) => {
  if (!isSlotWithItem(item) || inventoryType !== 'crafting') return true;
  if (!item.ingredients) return true;
  const leftInventory = store.getState().inventory.leftInventory;
  const ingredientItems = Object.entries(item.ingredients);

  const remainingItems = ingredientItems.filter((ingredient) => {
    const [item, count] = [ingredient[0], ingredient[1]];
    const globalItem = Items[item];

    if (count >= 1) {
      if (globalItem && globalItem.count >= count) return false;
    }

    const hasItem = leftInventory.items.find((playerItem) => {
      if (isSlotWithItem(playerItem) && playerItem.name === item) {
        if (count < 1) {
          if (playerItem.metadata?.durability >= count * 100) return true;

          return false;
        }
      }
    });

    return !hasItem;
  });

  return remainingItems.length === 0;
};

export const isSlotWithItem = (slot: Slot, strict: boolean = false): slot is SlotWithItem =>
  (slot.name !== undefined && slot.weight !== undefined) ||
  (strict && slot.name !== undefined && slot.count !== undefined && slot.weight !== undefined);

export const canStack = (sourceSlot: Slot, targetSlot: Slot) =>
  sourceSlot.name === targetSlot.name && isEqual(sourceSlot.metadata, targetSlot.metadata);

export const findAvailableSlot = (item: Slot, data: ItemData, items: Slot[]) => {
  if (!data.stack) return items.find((target) => target.name === undefined);

  const stackableSlot = items.find((target) => target.name === item.name && isEqual(target.metadata, item.metadata));

  return stackableSlot || items.find((target) => target.name === undefined);
};

export const getTargetInventory = (
  state: State,
  sourceType: Inventory['type'],
  targetType?: Inventory['type']
): { sourceInventory: Inventory; targetInventory: Inventory } => ({
  sourceInventory: sourceType === InventoryType.PLAYER ? state.leftInventory : state.rightInventory,
  targetInventory: targetType
    ? targetType === InventoryType.PLAYER
      ? state.leftInventory
      : state.rightInventory
    : sourceType === InventoryType.PLAYER
      ? state.rightInventory
      : state.leftInventory,
});

export const itemDurability = (metadata: any, curTime: number) => {
  // sorry dunak
  // it's ok linden i fix inventory
  if (metadata?.durability === undefined) return;

  let durability = metadata.durability;

  if (durability > 100 && metadata.degrade)
    durability = ((metadata.durability - curTime) / (60 * metadata.degrade)) * 100;

  if (durability < 0) durability = 0;

  return durability;
};

export const getTotalWeight = (items: Inventory['items']) =>
  items.reduce((totalWeight, slot) => (isSlotWithItem(slot) ? totalWeight + slot.weight : totalWeight), 0);

export const isContainer = (inventory: Inventory) => inventory.type === InventoryType.CONTAINER;

export const getItemData = async (itemName: string) => {
  const resp: ItemData | null = await fetchNui('getItemData', itemName);

  if (resp?.name) {
    Items[itemName] = resp;
    return resp;
  }
};

export const getItemUrl = (item: string | SlotWithItem) => {
  const isObj = typeof item === 'object';

  if (isObj) {
    if (!item.name) return;

    const metadata = item.metadata;

    // @todo validate urls and support webp
    if (metadata?.imageurl) return `${metadata.imageurl}`;
    if (metadata?.image) return `${imagepath}/${metadata.image}.png`;
  }

  const itemName = isObj ? (item.name as string) : item;
  const itemData = Items[itemName];

  if (!itemData) return `${imagepath}/${itemName}.png`;
  if (itemData.image) return itemData.image;

  itemData.image = `${imagepath}/${itemName}.png`;

  return itemData.image;
};

// ---------------------------------------------------------------------------------------------
// RedM / 1889 theme helpers
// ---------------------------------------------------------------------------------------------

/** Items flagged with `currency = true` (money, gold) are counted in cents. */
export const isCurrencyItem = (name?: string) => !!(name && Items[name]?.currency);

/** Converts an amount typed by the player (whole dollars) into an item count. */
export const toItemCount = (name: string | undefined, amount: number) =>
  isCurrencyItem(name) ? Math.round(amount * 100) : amount;

export const numberLocale = () => Locale.ui_number_locale || 'de-DE';

export const formatNumber = (value: number, digits = 0) =>
  value.toLocaleString(numberLocale(), { minimumFractionDigits: digits, maximumFractionDigits: digits });

/** Formats a currency amount stored in cents, e.g. 1250 -> "$12.50" or "1.25 Gold". */
export const formatCurrency = (name: string, cents: number) => {
  const value = (cents / 100).toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });

  return name === 'money' ? `${Locale.$ || '$'}${value}` : `${value} ${Items[name]?.label || name}`;
};

export const formatWeight = (grams: number) =>
  grams >= 1000 ? `${formatNumber(grams / 1000, grams % 1000 === 0 ? 0 : 1)} kg` : `${formatNumber(grams)} g`;

export const getItemCategory = (name?: string) => {
  if (!name) return undefined;
  const data = Items[name];
  return data?.category || (name.toUpperCase().startsWith('WEAPON_') ? 'weapon' : undefined);
};

/** Accent colours per item category (left edge of a slot). */
export const CATEGORY_COLOURS: Record<string, string> = {
  currency: '#4f6b34',
  food: '#9a7330',
  drink: '#3f6f80',
  alcohol: '#7d2c20',
  medicine: '#a53d36',
  tobacco: '#6e4a2a',
  horse: '#8c5a2a',
  herb: '#4d6e2e',
  pelt: '#7d5b3a',
  animal: '#6d5644',
  meat: '#8f3a2d',
  fish: '#3a6d6d',
  bait: '#6d6d3a',
  valuable: '#b8913f',
  collectible: '#76588a',
  document: '#56596e',
  tool: '#4c4a46',
  material: '#6d604c',
  container: '#5c4a38',
  misc: '#6b6153',
  weapon: '#2d2a27',
  melee: '#4c3b2a',
  throwable: '#6e3a1e',
  kit: '#3b4b5c',
  ammo: '#8b7a35',
  vorp: '#7a746a',
};

export const CATEGORY_ORDER = Object.keys(CATEGORY_COLOURS);

/** Two letter monogram used when an item has no image yet. */
export const itemMonogram = (label: string) => {
  const words = label.replace(/[()]/g, '').split(/[\s-]+/).filter(Boolean);
  if (words.length === 0) return '?';
  return (words.length === 1 ? words[0].slice(0, 2) : words[0][0] + words[1][0]).toUpperCase();
};
