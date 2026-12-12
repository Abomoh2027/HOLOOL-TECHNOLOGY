import React, { createContext, useCallback, useContext, useMemo, useState } from "react";
import type { StoreItem } from "../lib/api";

export type CartLine = StoreItem & { quantity: number };
type CartValue = {
  lines: CartLine[];
  count: number;
  subtotal: number;
  add: (item: StoreItem) => void;
  remove: (id: string, type: StoreItem["type"]) => void;
  setQuantity: (id: string, type: StoreItem["type"], quantity: number) => void;
  clear: () => void;
};

const CartContext = createContext<CartValue | undefined>(undefined);

export function CartProvider({ children }: { children: React.ReactNode }) {
  const [lines, setLines] = useState<CartLine[]>([]);

  const add = useCallback((item: StoreItem) => {
    if (!item.orderable) return;
    setLines((current) => {
      const existing = current.find((line) => line.id === item.id && line.type === item.type);
      if (existing) return current.map((line) =>
        line.id === item.id && line.type === item.type
          ? { ...line, quantity: Math.min(line.quantity + 1, 100000) }
          : line
      );
      return [...current, { ...item, quantity: 1 }];
    });
  }, []);

  const remove = useCallback((id: string, type: StoreItem["type"]) => {
    setLines((current) => current.filter((line) => !(line.id === id && line.type === type)));
  }, []);

  const setQuantity = useCallback((id: string, type: StoreItem["type"], quantity: number) => {
    if (quantity <= 0) {
      remove(id, type);
      return;
    }
    setLines((current) => current.map((line) =>
      line.id === id && line.type === type ? { ...line, quantity: Math.min(quantity, 100000) } : line
    ));
  }, [remove]);

  const clear = useCallback(() => setLines([]), []);

  const value = useMemo<CartValue>(() => ({
    lines,
    count: lines.reduce((total, item) => total + item.quantity, 0),
    subtotal: lines.reduce((total, item) => total + (item.price || 0) * item.quantity, 0),
    add, remove, setQuantity, clear
  }), [lines, add, remove, setQuantity, clear]);

  return <CartContext.Provider value={value}>{children}</CartContext.Provider>;
}

export function useCart() {
  const context = useContext(CartContext);
  if (!context) throw new Error("useCart must be used inside CartProvider");
  return context;
}
