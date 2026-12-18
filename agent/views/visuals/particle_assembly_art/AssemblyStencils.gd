extends RefCounted

## Original vector stencils for the three-dimensional sculptures. Only the
## worker samples these paths. White marks the body, red marks a second ink.
## The renderer receives coordinates and light levels, never the artwork.
const QUESTION := """
<path d="M133 144C153 4 390 9 381 150C376 248 252 229 252 319" stroke-width="55"/>
<circle cx="252" cy="439" r="37" fill="red"/>
"""

const KEY := """
<g transform="translate(253 245) rotate(36)">
  <circle cx="-133" cy="0" r="71" stroke-width="33"/>
  <circle cx="-133" cy="0" r="96" stroke-width="5"/>
  <path d="M-64 0H228" stroke-width="38" stroke-linecap="butt"/>
  <path d="M-44 -33V33M-18 -27V27" stroke-width="15"/>
  <path d="M10 -29H212" stroke-width="4"/>
  <path d="M94 9V67M150 9V47M210 7V82" stroke-width="32" stroke-linecap="butt"/>
  <path d="M204 80H223" stroke-width="13"/>
</g>
"""

const EYE := """
<path d="M26 260Q242 19 486 248Q247 449 26 260Z" stroke-width="13"/>
<path d="M42 224Q248 16 465 209M117 355Q231 422 351 365" stroke-width="5"/>
<circle cx="254" cy="249" r="99" stroke-width="10"/>
<circle cx="254" cy="249" r="65" stroke-width="31" stroke="red"/>
<circle cx="254" cy="249" r="30" stroke-width="5"/>
<path d="M190 73L204 103M254 43V99M316 75L305 105M99 130L123 153M413 128L391 153
         M192 400L183 425M254 414V466M322 399L330 423" stroke-width="8"/>
<path d="M218 183L227 210L253 220L227 229L218 256L208 229L181 220L208 210Z" fill="white"/>
<circle cx="281" cy="268" r="9" fill="red"/>
"""

const SATURN := """
<g transform="rotate(-23 256 256)">
  <path d="M128 231A130 130 0 0 1 384 231M137 310A130 130 0 0 0 375 310" stroke-width="14"/>
  <path d="M165 168Q255 194 347 168M140 205Q256 238 372 205M159 341Q251 365 353 341" stroke-width="5"/>
  <path d="M143 182Q251 217 369 182" stroke-width="9"/>
  <path d="M116 221C-166 259 199 347 461 279Q569 246 397 221" stroke-width="15" stroke="red"/>
  <path d="M116 204C-234 246 175 379 471 290Q603 237 396 204" stroke-width="5" stroke="red"/>
  <path d="M132 239C-65 280 557 310 442 250L383 239" stroke-width="5"/>
</g>
<path d="M97 61L105 92L134 100L105 108L97 139L89 108L60 100L89 92Z" fill="white"/>
<circle cx="416" cy="400" r="19" stroke-width="8"/>
"""

const BOOK := """
<path d="M255 402C204 327 115 336 58 349V92Q192 68 255 150Q320 68 454 92V349C385 335 304 334 255 402Z" stroke-width="12"/>
<path d="M39 117L24 390Q135 362 221 411Q255 454 290 411Q385 362 488 390L473 117" stroke-width="10"/>
<path d="M255 150V400M239 163V357M271 163V357" stroke-width="6"/>
<path d="M95 146Q171 135 212 176M95 184Q158 173 212 212M95 224Q156 211 185 240
         M95 265Q173 255 212 296M95 300Q134 293 158 302" stroke-width="7"/>
<path d="M302 289Q348 253 421 265M302 321Q352 290 402 299" stroke-width="7"/>
<path d="M358 119L373 167L418 179L373 193L358 237L344 193L301 179L344 167Z" fill="red"/>
<path d="M180 409L178 482L202 464L221 487L224 414Z" fill="red"/>
"""

const CRANE := """
<path d="M20 104L203 224L298 38L325 222L409 128L491 188L413 165L364 331L213 427L166 311Z" stroke-width="11"/>
<path d="M21 105L206 264L298 38L273 273L324 222L363 331L273 273L214 426L206 264L166 311
         M206 264L273 273M409 128L363 331M166 311L273 273M203 224L206 264" stroke-width="8"/>
<path d="M62 145L195 272L166 293ZM230 237L282 108L263 255Z" fill="white"/>
<path d="M225 401L277 291L344 333ZM383 257L411 148L457 173L414 165Z" fill="red"/>
<path d="M409 128L490 187" stroke-width="8" stroke="red"/>
"""

const QUILL := """
<path d="M103 366C72 279 120 158 189 124L177 175L223 99Q316 33 443 28
         Q450 123 386 212L314 240L364 237Q330 288 260 311L211 305L232 326Q172 362 103 366Z" stroke-width="10"/>
<path d="M52 480Q165 219 412 58" stroke-width="13" stroke="red"/>
<path d="M129 312Q103 230 158 163M156 272L176 200M190 235L230 122M226 197L273 96
         M262 163L318 70M303 128L364 60M137 333L214 313M165 300L287 272
         M202 258L322 222M244 213L377 171M284 174L402 128M329 136L411 87" stroke-width="7"/>
<path d="M28 489Q132 450 244 458T432 437" stroke-width="5"/>
"""

const NOTES := """
<path d="M161 374V103L419 33V305" stroke-width="24"/>
<path d="M161 107L419 36V103L161 177Z" fill="white"/>
<path d="M167 208L415 141" stroke-width="8"/>
<g transform="rotate(-24 105 397)">
  <ellipse cx="105" cy="397" rx="79" ry="55" fill="red"/>
</g>
<g transform="rotate(-24 359 326)">
  <ellipse cx="359" cy="326" rx="79" ry="55" fill="red"/>
</g>
<path d="M40 206L49 238L83 248L49 258L40 291L30 258L4 248L30 238Z
         M250 315L258 338L281 346L258 354L250 379L243 354L220 346L243 338Z" fill="white"/>
<path d="M424 379Q475 348 468 294M444 404Q506 371 497 303" stroke-width="7"/>
"""


const CRESCENT := """
<path d="M259 35C-17 161 236 513 472 319C412 527 86 507 44 294C15 155 117 45 259 35Z" fill="white"/>
<path d="M166 82C-25 229 151 512 369 421" stroke-width="7" stroke="red"/>
<path d="M341 71L360 144L432 165L360 183L341 260L322 183L249 165L322 144Z" fill="red"/>
<path d="M211 187L219 218L250 226L219 234L211 266L203 234L173 226L203 218Z
         M437 243L443 263L465 269L443 275L437 296L430 275L409 269L430 263Z" fill="white"/>
"""

const SAIL := """
<path d="M53 354Q211 385 460 325L392 400H111Z" stroke-width="12"/>
<path d="M96 379L419 355L387 385L117 392Z" fill="white"/>
<path d="M253 48V353M266 78Q391 186 424 299Q344 286 266 326Z" stroke-width="10"/>
<path d="M227 65Q88 197 64 313Q142 287 227 327Q191 194 227 65Z" stroke-width="13"/>
<path d="M197 135Q115 218 93 289Q132 280 192 299Q175 200 197 135Z" fill="white"/>
<path d="M288 132L288 296Q333 273 391 277Q356 207 288 132Z" stroke="red" stroke-width="8"/>
<path d="M258 35L353 64L258 90Z" fill="red"/>
<path d="M20 429Q72 407 133 429T252 429T371 429T490 429M127 461Q176 441 240 461T382 461" stroke-width="7"/>
"""

const MOUNTAIN := """
<path d="M207 53Q231 36 293 70L279 102L262 351L218 364Q239 100 207 53Z
         M43 163Q85 160 106 199L99 225L98 373Q223 346 396 342L415 176L397 133Q436 121 475 166
         L452 208L430 411L404 442L380 409L388 383Q174 385 83 430L47 400L57 362L59 215Z" fill="white"/>
<path d="M200 340L216 167M286 288L274 335M114 251L110 342M467 266L444 399" stroke-width="5"/>
<path d="M46 61H114V130H46Z M68 62V110H97V88H83M97 111V130" stroke="red" stroke-width="9"/>
"""

const WATER := """
<path d="M209 36Q243 21 294 60L278 99L277 400Q272 458 216 487Q213 448 134 408Q210 417 224 398L232 86Z
         M37 179Q96 183 171 150L208 178Q146 343 12 395Q106 305 136 211L73 234Z
         M279 159Q306 210 319 210Q401 128 394 86Q427 82 462 136Q411 168 331 230
         Q403 322 503 347L435 379L405 370Q299 274 273 188Z" fill="white"/>
<path d="M205 341L217 161M298 311L296 376M63 258L109 239M387 208L441 165" stroke-width="4"/>
<path d="M46 61H114V130H46Z M68 62V110H97V88H83M97 111V130" stroke="red" stroke-width="9"/>
"""

const HEART := """
<path d="M256 476C213 421 22 307 24 174C26 29 182 0 256 116C330 0 486 29 488 174C490 307 299 421 256 476Z" fill="white"/>
<path d="M65 178C74 90 154 70 207 120Q119 93 65 178Z" fill="red"/>
"""

const STAR := """
<path d="M256 21L336 168L505 202L387 320L410 492L256 415L102 492L125 320L7 202L176 168Z" fill="white"/>
<path d="M256 276L256 21L336 168ZM256 276L505 202L387 320ZM256 276L410 492L256 415Z
         M256 276L102 492L125 320ZM256 276L7 202L176 168Z" fill="red"/>
"""

const INFINITY_LOOP := """
<g transform="rotate(-37 256 256)">
  <path d="M256 256C198 189 154 155 100 155A101 101 0 1 0 100 357C154 357 198 323 256 256
           C314 189 358 155 412 155A101 101 0 1 1 412 357C358 357 314 323 256 256Z" stroke-width="71"/>
  <path d="M53 168C131 119 219 212 256 256S378 392 459 344" stroke-width="12" stroke="red"/>
</g>
"""
