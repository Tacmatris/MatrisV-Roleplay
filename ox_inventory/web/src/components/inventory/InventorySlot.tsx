import React, { useCallback, useRef } from 'react';
import { DragSource, Inventory, InventoryType, Slot, SlotWithItem } from '../../typings';
import { useDrag, useDragDropManager, useDrop } from 'react-dnd';
import { useAppDispatch } from '../../store';
import WeightBar from '../utils/WeightBar';
import { onDrop } from '../../dnd/onDrop';
import { onBuy } from '../../dnd/onBuy';
import { Items } from '../../store/items';
import {
  CATEGORY_COLOURS,
  canCraftItem,
  canPurchaseItem,
  formatCurrency,
  formatNumber,
  formatWeight,
  getItemCategory,
  getItemUrl,
  isCurrencyItem,
  isSlotWithItem,
} from '../../helpers';
import ItemImage from '../utils/ItemImage';
import { onUse } from '../../dnd/onUse';
import { onCraft } from '../../dnd/onCraft';
import useNuiEvent from '../../hooks/useNuiEvent';
import { ItemsPayload } from '../../reducers/refreshSlots';
import { closeTooltip, openTooltip } from '../../store/tooltip';
import { openContextMenu } from '../../store/contextMenu';
import { useMergeRefs } from '@floating-ui/react';

interface SlotProps {
  inventoryId: Inventory['id'];
  inventoryType: Inventory['type'];
  inventoryGroups: Inventory['groups'];
  item: Slot;
  dimmed?: boolean;
}

const InventorySlot: React.ForwardRefRenderFunction<HTMLDivElement, SlotProps> = (
  { item, inventoryId, inventoryType, inventoryGroups, dimmed },
  ref
) => {
  const manager = useDragDropManager();
  const dispatch = useAppDispatch();
  const timerRef = useRef<number | null>(null);

  const canDrag = useCallback(() => {
    return canPurchaseItem(item, { type: inventoryType, groups: inventoryGroups }) && canCraftItem(item, inventoryType);
  }, [item, inventoryType, inventoryGroups]);

  const [{ isDragging }, drag] = useDrag<DragSource, void, { isDragging: boolean }>(
    () => ({
      type: 'SLOT',
      collect: (monitor) => ({
        isDragging: monitor.isDragging(),
      }),
      item: () =>
        isSlotWithItem(item, inventoryType !== InventoryType.SHOP)
          ? {
              inventory: inventoryType,
              item: {
                name: item.name,
                slot: item.slot,
              },
              image: item?.name && `url(${getItemUrl(item)})`,
            }
          : null,
      canDrag,
    }),
    [inventoryType, item]
  );

  const [{ isOver }, drop] = useDrop<DragSource, void, { isOver: boolean }>(
    () => ({
      accept: 'SLOT',
      collect: (monitor) => ({
        isOver: monitor.isOver(),
      }),
      drop: (source) => {
        dispatch(closeTooltip());
        switch (source.inventory) {
          case InventoryType.SHOP:
            onBuy(source, { inventory: inventoryType, item: { slot: item.slot } });
            break;
          case InventoryType.CRAFTING:
            onCraft(source, { inventory: inventoryType, item: { slot: item.slot } });
            break;
          default:
            onDrop(source, { inventory: inventoryType, item: { slot: item.slot } });
            break;
        }
      },
      canDrop: (source) =>
        (source.item.slot !== item.slot || source.inventory !== inventoryType) &&
        inventoryType !== InventoryType.SHOP &&
        inventoryType !== InventoryType.CRAFTING,
    }),
    [inventoryType, item]
  );

  useNuiEvent('refreshSlots', (data: { items?: ItemsPayload | ItemsPayload[] }) => {
    if (!isDragging && !data.items) return;
    if (!Array.isArray(data.items)) return;

    const itemSlot = data.items.find(
      (dataItem) => dataItem.item.slot === item.slot && dataItem.inventory === inventoryId
    );

    if (!itemSlot) return;

    manager.dispatch({ type: 'dnd-core/END_DRAG' });
  });

  const connectRef = (element: HTMLDivElement | null) => {
    if (!element) return;
    drag(drop(element));
  };

  const handleContext = (event: React.MouseEvent<HTMLDivElement>) => {
    event.preventDefault();
    if (inventoryType !== 'player' || !isSlotWithItem(item)) return;

    dispatch(openContextMenu({ item, coords: { x: event.clientX, y: event.clientY } }));
  };

  const handleClick = (event: React.MouseEvent<HTMLDivElement>) => {
    dispatch(closeTooltip());
    if (timerRef.current) clearTimeout(timerRef.current);
    if (event.ctrlKey && isSlotWithItem(item) && inventoryType !== 'shop' && inventoryType !== 'crafting') {
      onDrop({ item: item, inventory: inventoryType });
    } else if (event.altKey && isSlotWithItem(item) && inventoryType === 'player') {
      onUse(item);
    }
  };

  const refs = useMergeRefs([connectRef, ref]);

  const hasItem = isSlotWithItem(item);
  const label = hasItem ? item.metadata?.label || Items[item.name]?.label || item.name : '';
  const category = hasItem ? getItemCategory(item.name) : undefined;
  const isHotslot = inventoryType === 'player' && item.slot <= 5;
  const unavailable =
    !canPurchaseItem(item, { type: inventoryType, groups: inventoryGroups }) || !canCraftItem(item, inventoryType);

  const amountText = (() => {
    if (!hasItem || !item.count) return '';
    if (isCurrencyItem(item.name)) return formatCurrency(item.name, item.count);
    return `×${formatNumber(item.count)}`;
  })();

  const priceText = (() => {
    if (!hasItem || inventoryType !== 'shop' || item.price === undefined || item.price <= 0) return null;
    const currency = item.currency || 'money';
    if (isCurrencyItem(currency)) return formatCurrency(currency, item.price);
    return `${formatNumber(item.price)}× ${Items[currency]?.label || currency}`;
  })();

  return (
    <div
      ref={refs}
      onContextMenu={handleContext}
      onClick={handleClick}
      className={[
        'inventory-slot',
        hasItem ? 'filled' : 'empty',
        isOver ? 'drop-over' : '',
        dimmed ? 'dimmed' : '',
        unavailable ? 'unavailable' : '',
      ].join(' ')}
      style={
        {
          '--cat-color': (category && CATEGORY_COLOURS[category]) || 'transparent',
          opacity: isDragging ? 0.4 : undefined,
        } as React.CSSProperties
      }
    >
      {isHotslot && <div className="inventory-slot-number">{item.slot}</div>}
      {hasItem && (
        <div
          className="item-slot-wrapper"
          onMouseEnter={() => {
            timerRef.current = window.setTimeout(() => {
              dispatch(openTooltip({ item, inventoryType }));
            }, 500) as unknown as number;
          }}
          onMouseLeave={() => {
            dispatch(closeTooltip());
            if (timerRef.current) {
              clearTimeout(timerRef.current);
              timerRef.current = null;
            }
          }}
        >
          <div className="item-slot-header-wrapper">
            <div className="item-slot-info-wrapper">
              {item.weight > 0 && !isCurrencyItem(item.name) && <p className="item-slot-weight">{formatWeight(item.weight)}</p>}
              {amountText && (
                <p className={isCurrencyItem(item.name) ? 'item-slot-money' : 'item-slot-count'}>{amountText}</p>
              )}
            </div>
          </div>
          <ItemImage url={getItemUrl(item as SlotWithItem)} label={label} className="slot-image" />
          <div className="item-slot-footer">
            {inventoryType !== 'shop' && item?.durability !== undefined && (
              <WeightBar percent={item.durability} durability />
            )}
            {priceText && (
              <div className={`item-slot-price ${item.currency && item.currency !== 'money' ? 'alt-currency' : ''}`}>
                <p>{priceText}</p>
              </div>
            )}
            <div className="inventory-slot-label-box">
              <div className="inventory-slot-label-text">{label}</div>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};

export default React.memo(React.forwardRef(InventorySlot));
