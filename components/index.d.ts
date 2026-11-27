/** Render a screen, component sheet or diagram into an element. */
export interface SalonMarianApi {
  mount(target: string | HTMLElement, view: string): void;
  figures: object;
}
