/// <reference types="vite/client" />

interface Window {
  /** Aviso de retiros con aprobacion (public/imp-extra-v1.js); null si la moneda es automatica */
  __impAviso?: (symbol: string) => string | null;
}
