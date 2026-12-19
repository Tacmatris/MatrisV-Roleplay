import React, { useState } from 'react';
import {
  CATEGORY_COLOURS,
  formatCurrency,
  formatNumber,
  getItemCategory,
  getItemUrl,
  isCurrencyItem,
  isSlotWithItem,
} from '../../helpers';
import ItemImage from '../utils/ItemImage';
import useNuiEvent from '../../hooks/useNuiEvent';
import { Items } from '../../store/items';
import WeightBar from '../utils/WeightBar';
import { useAppSelector } from '../../store';
import { selectLeftInventory } from '../../store/inventory';
import { SlotWithItem } from '../../typings';
import SlideUp from '../utils/transitions/SlideUp';

const InventoryHotbar: React.FC = () => {
  const [hotbarVisible, setHotbarVisible] = useState(false);
  const items = useAppSelector(selectLeftInventory).items.slice(0, 5);

  //stupid fix for timeout
  const [handle, setHandle] = useState<ReturnType<typeof setTimeout>>();
  useNuiEvent('toggleHotbar', () => {
    if (hotbarVisible) {
      setHotbarVisible(false);
    } else {
      if (handle) clearTimeout(handle);
      setHotbarVisible(true);
      setHandle(setTimeout(() => setHotbarVisible(false), 3000));
    }
  });

  return (
    <SlideUp in={hotbarVisible}>
      <div className="hotbar-container">
        {items.map((item) => {
          const label = isSlotWithItem(item) ? item.metadata?.label || Items[item.name]?.label || item.name : '';
          const category = isSlotWithItem(item) ? getItemCategory(item.name) : undefined;

          return (
            <div
              className={`hotbar-item-slot ${isSlotWithItem(item) ? 'filled' : 'empty'}`}
              style={{ '--cat-color': (category && CATEGORY_COLOURS[category]) || 'transparent' } as React.CSSProperties}
              key={`hotbar-${item.slot}`}
            >
              <div className="inventory-slot-number">{item.slot}</div>
              {isSlotWithItem(item) && (
                <div className="item-slot-wrapper">
                  <div className="item-slot-header-wrapper">
                    <div className="item-slot-info-wrapper">
                      {item.count ? (
                        <p className={isCurrencyItem(item.name) ? 'item-slot-money' : 'item-slot-count'}>
                          {isCurrencyItem(item.name) ? formatCurrency(item.name, item.count) : `×${formatNumber(item.count)}`}
                        </p>
                      ) : null}
                    </div>
                  </div>
                  <ItemImage url={getItemUrl(item as SlotWithItem)} label={label} className="slot-image" />
                  <div className="item-slot-footer">
                    {item?.durability !== undefined && <WeightBar percent={item.durability} durability />}
                    <div className="inventory-slot-label-box">
                      <div className="inventory-slot-label-text">{label}</div>
                    </div>
                  </div>
                </div>
              )}
            </div>
          );
        })}
      </div>
    </SlideUp>
  );
};

export default InventoryHotbar;
