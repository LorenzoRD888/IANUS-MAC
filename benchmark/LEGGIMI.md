# Ianus benchmark (100 test cases)

- `casi.json`: the 100 cases (50 Mac, 25 iPhone dictionary only, 25 iPhone automatic detection).
- In the apps: Mac → 🛡 menu → "Run benchmark (test cases)…"; iPhone → Settings → More → Advanced → "Run benchmark".
- To change the cases: edit `fai_casi.py`, then
  `python3 fai_casi.py casi.json && python3 fai_swift.py casi.json Benchmark.swift.txt`
  and replace the `Benchmark` block at the end of Coordinatore.swift (Mac) and IanusiPhoneApp.swift (iPhone).
