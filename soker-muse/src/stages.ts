import type { WaitKind } from './contract';

// Choreography and drawings from the Soker reference. Progress is applied on the existing nodes.
export const stageArt: Record<WaitKind, string> = {
  like: `<div class="stage-art" aria-hidden="true">
            <div class="like-track"></div>
            <div class="like-fill"></div>
            <!-- Target heart flag at right end -->
            <div class="like-heart">❤️</div>
            <!-- Running Soker pushing 👍 -->
            <div class="like-runner">
              <svg viewBox="0 0 88 46" >
                <circle class="anim-dust-1" cx="10" cy="39" r="2.6" fill="#D4D4D8"/>
                <circle class="anim-dust-2" cx="4" cy="36" r="1.8" fill="#E4E4E7"/>
                <g class="anim-run-bob">
                  <!-- Legs -->
                  <line class="anim-leg-l" x1="25" y1="33" x2="22" y2="43" stroke="#8C7B6B" stroke-width="3" stroke-linecap="round"/>
                  <line class="anim-leg-r" x1="33" y1="33" x2="36" y2="43" stroke="#8C7B6B" stroke-width="3" stroke-linecap="round"/>
                  <!-- Plush body leaning forward -->
                  <path d="M16 34 C16 14, 21 6, 30 6 C39 6, 43 14, 43 34 Z" fill="#D9CBBF"/>
                  <ellipse cx="32" cy="19" rx="7.5" ry="6" fill="#FFF3E6"/>
                  <circle cx="30" cy="18.5" r="1.2" fill="#231F20"/>
                  <circle cx="35.5" cy="18.5" r="1.2" fill="#231F20"/>
                  <ellipse cx="37.5" cy="20.5" rx="1.6" ry="0.9" fill="#F2A69A" opacity="0.65"/>
                  <!-- Pushing arm -->
                  <line x1="40" y1="24" x2="50" y2="23" stroke="#BBA998" stroke-width="3.2" stroke-linecap="round"/>
                </g>
                <!-- Big Like bubble being pushed -->
                <g transform="translate(50, 9)">
                  <rect x="0" y="0" width="28" height="26" rx="9" fill="#FFFFFF" stroke="#E5E5E7" stroke-width="1"/>
                  <text x="14" y="18" text-anchor="middle" font-size="14">👍</text>
                </g>
              </svg>
            </div>
          </div>`,
  comment: `<div class="stage-art" aria-hidden="true">
            <svg viewBox="0 0 240 50" >
              <path d="M46 32 Q125 6 205 26" fill="none" stroke="#D4D4D8" stroke-width="1.5" stroke-dasharray="4 4"/>
              <!-- Soker tossing -->
              <g transform="translate(8, 6)">
                <path d="M6 38 C6 17, 11 9, 20 9 C29 9, 34 17, 34 38 Z" fill="#D9CBBF"/>
                <ellipse cx="21" cy="22" rx="7.5" ry="6" fill="#FFF3E6"/>
                <circle cx="19" cy="21.5" r="1.2" fill="#231F20"/><circle cx="24.5" cy="21.5" r="1.2" fill="#231F20"/>
                <path d="M20 24 Q22 25.6 24 24" fill="none" stroke="#5C4A3E" stroke-width="1.1" stroke-linecap="round"/>
              </g>
              <!-- Flying paper plane -->
              <g transform="translate(46, 22)"><g class="anim-plane">
                <path d="M0 7 L18 0 L12 13 L8 8 Z" fill="#111111"/>
              </g>
              </g>
              <!-- Destination comment bubble -->
              <g transform="translate(202, 16)">
                <rect x="0" y="0" width="26" height="20" rx="7" fill="#FFFFFF" stroke="#E5E5E7"/>
                <line x1="6" y1="8" x2="20" y2="8" stroke="#111111" stroke-width="1.8" stroke-linecap="round"/>
                <line x1="6" y1="13" x2="15" y2="13" stroke="#A1A1AA" stroke-width="1.8" stroke-linecap="round"/>
              </g>
            </svg>
          </div>`,
  think: `<div class="stage-art" aria-hidden="true">
            <svg viewBox="0 0 180 50" >
              <g transform="translate(6, 5)">
                <path d="M6 40 C6 18, 11 10, 20 10 C29 10, 34 18, 34 40 Z" fill="#D9CBBF"/>
                <ellipse cx="20" cy="23" rx="7.5" ry="6" fill="#FFF3E6"/>
                <circle cx="17.5" cy="22.5" r="1.2" fill="#231F20"/><circle cx="22.5" cy="22.5" r="1.2" fill="#231F20"/>
                <circle class="anim-td-1" cx="35" cy="9" r="2" fill="#A1A1AA"/>
                <circle class="anim-td-2" cx="41" cy="5" r="2.4" fill="#71717A"/>
                <circle class="anim-td-3" cx="48" cy="3" r="2.8" fill="#111111"/>
              </g>
              <!-- Article page -->
              <rect x="64" y="9" width="82" height="34" rx="7" fill="#FFFFFF" stroke="#E5E5E7"/>
              <line x1="74" y1="18" x2="134" y2="18" stroke="#D4D4D8" stroke-width="2.2" stroke-linecap="round"/>
              <line x1="74" y1="26" x2="124" y2="26" stroke="#111111" stroke-width="2.2" stroke-linecap="round"/>
              <line x1="74" y1="34" x2="112" y2="34" stroke="#D4D4D8" stroke-width="2.2" stroke-linecap="round"/>
              <!-- Sweeping magnifying glass -->
              <g transform="translate(86, 15)"><g class="anim-glass">
                <circle cx="10" cy="10" r="8" fill="rgba(255,255,255,0.65)" stroke="#111111" stroke-width="2.2"/>
                <line x1="16" y1="16" x2="22" y2="22" stroke="#111111" stroke-width="2.5" stroke-linecap="round"/>
              </g></g>
            </svg>
          </div>`,
  douyin: `<div class="stage-art" aria-hidden="true">
            <svg viewBox="0 0 210 50" >
              <g transform="translate(8, 5)">
                <path d="M6 40 C6 18, 11 10, 20 10 C29 10, 34 18, 34 40 Z" fill="#D9CBBF"/>
                <ellipse cx="21" cy="23" rx="7.5" ry="6" fill="#FFF3E6"/>
                <circle cx="19" cy="22.5" r="1.2" fill="#231F20"/><circle cx="24.5" cy="22.5" r="1.2" fill="#231F20"/>
              </g>
              <g transform="translate(42, 24)"><g class="anim-beam">
                <path d="M0 0 L72 -18 L72 18 Z" fill="rgba(245,158,11,0.16)"/>
              </g>
              </g>
              <rect x="116" y="8" width="76" height="10" rx="5" fill="#FFFFFF"/>
              <rect x="116" y="21" width="60" height="10" rx="5" fill="#FFFFFF"/>
              <rect x="116" y="34" width="68" height="10" rx="5" fill="#FFFFFF"/>
              <text class="anim-star" x="180" y="16" font-size="11">✨</text>
              <text class="anim-star" x="166" y="42" font-size="11">⭐</text>
            </svg>
          </div>`,
  sync: `<div class="stage-art" aria-hidden="true">
            <svg viewBox="0 0 210 50" >
              <g class="sync-carrier"><g class="anim-waddle">
                <path d="M6 39 C6 18, 11 10, 20 10 C29 10, 34 18, 34 39 Z" fill="#D9CBBF"/>
                <ellipse cx="21" cy="22" rx="7.5" ry="6" fill="#FFF3E6"/>
                <circle cx="19" cy="21.5" r="1.2" fill="#231F20"/><circle cx="24.5" cy="21.5" r="1.2" fill="#231F20"/>
                <rect x="30" y="18" width="16" height="14" rx="4" fill="#FFFFFF" stroke="#111111" stroke-width="1.4"/>
                <line x1="34" y1="24" x2="42" y2="24" stroke="#111111" stroke-width="1.5" stroke-linecap="round"/>
              </g>
              </g>
              <rect x="166" y="14" width="32" height="28" rx="7" fill="#FFFFFF" stroke="#E5E5E7"/>
              <text x="182" y="32" text-anchor="middle" font-size="12">🗂️</text>
            </svg>
          </div>`,
};
