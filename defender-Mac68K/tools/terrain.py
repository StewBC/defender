"""Pack the host-generated field and scanner for Rez."""
from pathlib import Path
import sys
from sprites import write_changed

data = Path(sys.argv[1]).read_bytes()
lines = ["data 'DMap' (128) {"]
lines.extend('    $"' + data[i:i+32].hex() + '"' for i in range(0, len(data), 32))
lines.append("};")
write_changed(Path(sys.argv[2]), ("\n".join(lines) + "\n").encode("ascii"))
