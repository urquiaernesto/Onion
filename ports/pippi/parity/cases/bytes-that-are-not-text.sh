# Bytes are hashed as they come: high ones, and ones that are not UTF-8.
printf 'ñú.png' | pippi
printf '\377\376\200\201' | pippi
printf 'Roms/\351t\351 \377\377\377\377\377\377\377.zip' | pippi
