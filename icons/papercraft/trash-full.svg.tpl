<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Trash (Full)</title>
  <desc>A full tapered waste-bin seen from the front: pale paper sheets and a colorful slip peeking over the rim, pushing the gradient lid at a jaunty tilt.</desc>
  <defs>
    <linearGradient id="binLidFull" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- Overflowing paper sheets behind the front rim -->
    <g transform="rotate(-14 196 168)">
      <rect x="148" y="114" width="104" height="104" rx="12" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
      <rect x="148" y="114" width="104" height="104" rx="12" fill="{{ icon_paper }}"/>
      <rect x="166" y="138" width="62" height="10" rx="5" fill="{{ icon_ink }}" opacity=".7"/>
      <rect x="166" y="158" width="48" height="10" rx="5" fill="{{ icon_ink }}" opacity=".45"/>
    </g>

    <g transform="rotate(11 292 162)">
      <rect x="242" y="110" width="104" height="100" rx="12" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
      <rect x="242" y="110" width="104" height="100" rx="12" fill="{{ icon_paper }}"/>
      <rect x="260" y="134" width="64" height="10" rx="5" fill="{{ icon_ink }}" opacity=".65"/>
      <rect x="260" y="154" width="52" height="10" rx="5" fill="{{ icon_ink }}" opacity=".4"/>
    </g>

    <!-- Highlight scrap in icon_mark -->
    <g transform="rotate(-5 246 156)">
      <rect x="212" y="122" width="76" height="72" rx="12" fill="{{ icon_shadow }}" transform="translate(0 5)"/>
      <rect x="212" y="122" width="76" height="72" rx="12" fill="{{ icon_mark }}"/>
    </g>

    <!-- Tapered bin body -->
    <path d="M132 176H380L358 410Q356 430 336 430H176Q156 430 154 410Z" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <path d="M132 176H380L358 410Q356 430 336 430H176Q156 430 154 410Z" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>

    <!-- Vertical bin slots -->
    <g fill="{{ icon_edge }}">
      <rect x="186" y="222" width="22" height="156" rx="11"/>
      <rect x="245" y="222" width="22" height="156" rx="11"/>
      <rect x="304" y="222" width="22" height="156" rx="11"/>
    </g>

    <!-- Jauntily tilted lid propped up by the papers -->
    <g transform="rotate(12 266 126)">
      <rect x="224" y="78" width="84" height="34" rx="13" fill="{{ icon_shadow }}" transform="translate(0 5)"/>
      <rect x="224" y="78" width="84" height="34" rx="13" fill="{{ icon_mark }}"/>
      <rect x="244" y="91" width="44" height="9" rx="4.5" fill="{{ icon_shadow }}" opacity=".38"/>

      <rect x="122" y="106" width="288" height="42" rx="15" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
      <rect x="122" y="106" width="288" height="42" rx="15" fill="url(#binLidFull)"/>
    </g>
  </g>
</svg>
