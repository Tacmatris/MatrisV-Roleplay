import React, { useEffect, useMemo, useRef, useState } from 'react';
import { Inventory } from '../../typings';
import WeightBar from '../utils/WeightBar';
import InventorySlot from './InventorySlot';
import { CATEGORY_ORDER, formatNumber, getItemCategory, getTotalWeight, isSlotWithItem } from '../../helpers';
import { useAppSelector } from '../../store';
import { useIntersection } from '../../hooks/useIntersection';
import { Items } from '../../store/items';
import { Locale } from '../../store/locale';

const PAGE_SIZE = 30;

const InventoryGrid: React.FC<{ inventory: Inventory }> = ({ inventory }) => {
  const weight = useMemo(
    () => (inventory.maxWeight !== undefined ? Math.floor(getTotalWeight(inventory.items) * 1000) / 1000 : 0),
    [inventory.maxWeight, inventory.items]
  );
  const [page, setPage] = useState(0);
  const [search, setSearch] = useState('');
  const [category, setCategory] = useState('');
  const containerRef = useRef(null);
  const { ref, entry } = useIntersection({ threshold: 0.5 });
  const isBusy = useAppSelector((state) => state.inventory.isBusy);

  useEffect(() => {
    if (entry && entry.isIntersecting) {
      setPage((prev) => ++prev);
    }
  }, [entry]);

  // reset the filter when another inventory is opened on this side
  useEffect(() => {
    setSearch('');
    setCategory('');
  }, [inventory.id]);

  // categories that exist in this inventory, in a fixed order
  const categories = useMemo(() => {
    const found = new Set<string>();

    for (const slot of inventory.items) {
      if (isSlotWithItem(slot)) {
        const cat = getItemCategory(slot.name);
        if (cat) found.add(cat);
      }
    }

    return CATEGORY_ORDER.filter((cat) => found.has(cat));
  }, [inventory.items]);

  const filterActive = search.trim() !== '' || category !== '';
  const needle = search.trim().toLowerCase();

  const matches = (slot: Inventory['items'][number]) => {
    if (!filterActive) return true;
    if (!isSlotWithItem(slot)) return false;
    if (category && getItemCategory(slot.name) !== category) return false;
    if (!needle) return true;
    const label = (slot.metadata?.label || Items[slot.name]?.label || slot.name).toLowerCase();
    return label.includes(needle) || slot.name.toLowerCase().includes(needle);
  };

  const showFilter = inventory.items.length > 10 && inventory.type !== 'crafting';
  const percent = inventory.maxWeight ? (weight / inventory.maxWeight) * 100 : 0;

  return (
    <div className={`inventory-panel inventory-panel-${inventory.type}`}>
      <div className="inventory-grid-wrapper" style={{ pointerEvents: isBusy ? 'none' : 'auto' }}>
        <div className="inventory-grid-header">
          <div className="inventory-grid-header-wrapper">
            <p className="inventory-grid-title">{inventory.label}</p>
            {inventory.maxWeight ? (
              <p className="inventory-grid-weight">
                {formatNumber(weight / 1000, 1)} / {formatNumber(inventory.maxWeight / 1000, 1)} kg
              </p>
            ) : null}
          </div>
          {inventory.maxWeight ? <WeightBar percent={percent} /> : <div className="inventory-grid-rule" />}
          {showFilter && (
            <div className="inventory-filter">
              <input
                className="inventory-filter-search"
                type="text"
                value={search}
                placeholder={Locale.ui_search || 'Suchen …'}
                onChange={(event) => setSearch(event.target.value)}
              />
              <select
                className="inventory-filter-category"
                value={category}
                onChange={(event) => setCategory(event.target.value)}
              >
                <option value="">{Locale.ui_all || 'Alles'}</option>
                {categories.map((cat) => (
                  <option key={cat} value={cat}>
                    {Locale[`ui_category_${cat}`] || cat}
                  </option>
                ))}
              </select>
            </div>
          )}
        </div>
        <div className="inventory-grid-container" ref={containerRef}>
          <>
            {inventory.items.slice(0, (page + 1) * PAGE_SIZE).map((item, index) => (
              <InventorySlot
                key={`${inventory.type}-${inventory.id}-${item.slot}`}
                item={item}
                ref={index === (page + 1) * PAGE_SIZE - 1 ? ref : null}
                inventoryType={inventory.type}
                inventoryGroups={inventory.groups}
                inventoryId={inventory.id}
                dimmed={!matches(item)}
              />
            ))}
          </>
        </div>
      </div>
    </div>
  );
};

export default InventoryGrid;
