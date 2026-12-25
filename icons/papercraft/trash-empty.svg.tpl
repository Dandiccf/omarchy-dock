<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Trash (Empty)</title>
  <desc>A sleek tapered waste-bin seen from the front: a dark body with three vertical slots, a gradient lid resting neatly on top, and a centered handle in the highlight color, each piece with a hard shadow.</desc>
  <defs>
    <linearGradient id="binLid" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- Tapered bin body -->
    <path d="M132 168H380L358 408Q356 428 336 428H176Q156 428 154 408Z" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <path d="M132 168H380L358 408Q356 428 336 428H176Q156 428 154 408Z" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>

    <!-- Vertical bin slots -->
    <g fill="{{ icon_edge }}">
      <rect x="186" y="216" width="22" height="160" rx="11"/>
      <rect x="245" y="216" width="22" height="160" rx="11"/>
      <rect x="304" y="216" width="22" height="160" rx="11"/>
    </g>

    <!-- Handle on top of the lid -->
    <rect x="214" y="92" width="84" height="36" rx="14" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
    <rect x="214" y="92" width="84" height="36" rx="14" fill="{{ icon_mark }}"/>
    <rect x="234" y="106" width="44" height="10" rx="5" fill="{{ icon_shadow }}" opacity=".38"/>

    <!-- Neat level lid -->
    <rect x="112" y="122" width="288" height="44" rx="16" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
    <rect x="112" y="122" width="288" height="44" rx="16" fill="url(#binLid)"/>
  </g>
</svg>
