const paths = {
  wifi: '<path d="M12 20h.01M2 8.82a15 15 0 0 1 20 0M5 12.86a10 10 0 0 1 14 0M8.5 16.43a5 5 0 0 1 7 0"/>',
  battery: '<rect x="2" y="7" width="17" height="10" rx="2"/><path d="M22 11v2M6 11v2m3-2v2m3-2v2m3-2v2"/>',
  sparkles: '<path d="M9.94 14.34 9 17l-.94-2.66a2 2 0 0 0-1.22-1.22L4 12l2.84-1.12a2 2 0 0 0 1.22-1.22L9 7l.94 2.66a2 2 0 0 0 1.22 1.22L14 12l-2.84 1.12a2 2 0 0 0-1.22 1.22ZM18 3v6m-3-3h6m-3 8v6m-3-3h6"/>',
  users: '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2m20 0v-2a4 4 0 0 0-3-3.9M16 3.1a4 4 0 0 1 0 7.8"/><circle cx="9" cy="7" r="4"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  mic: '<rect x="9" y="2" width="6" height="13" rx="3"/><path d="M5 10v2a7 7 0 0 0 14 0v-2m-7 9v3"/>',
  compass: '<circle cx="12" cy="12" r="10"/><path d="m16 8-2.5 5.5L8 16l2.5-5.5L16 8Z"/>',
  message: '<path d="M7.9 19.2 3 21l1.8-4.9A9 9 0 1 1 7.9 19.2Z"/>',
  target: '<circle cx="12" cy="12" r="10"/><circle cx="12" cy="12" r="6"/><circle cx="12" cy="12" r="2"/>',
  close: '<path d="m6 6 12 12M18 6 6 18"/>'
};

export function useIcons(root: ParentNode) {
  for (const node of root.querySelectorAll<HTMLElement>('[data-icon]')) {
    const icon = node.dataset.icon as keyof typeof paths;
    node.innerHTML = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${paths[icon]}</svg>`;
    node.setAttribute('aria-hidden', 'true');
  }
}
