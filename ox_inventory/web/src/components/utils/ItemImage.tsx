import React, { useEffect, useState } from 'react';
import { itemMonogram } from '../../helpers';

/**
 * Item picture with a stamped monogram as fallback, so items without an image
 * (web/images/<item>.png not added yet) still look intentional.
 */
const ItemImage: React.FC<{ url?: string; label: string; className?: string }> = ({ url, label, className }) => {
  const [failed, setFailed] = useState(!url);

  useEffect(() => setFailed(!url), [url]);

  if (failed || !url) {
    return (
      <div className={`item-image-placeholder ${className || ''}`}>
        <span>{itemMonogram(label)}</span>
      </div>
    );
  }

  return (
    <img
      className={`item-image ${className || ''}`}
      src={url}
      alt=""
      draggable={false}
      onError={() => setFailed(true)}
    />
  );
};

export default React.memo(ItemImage);
