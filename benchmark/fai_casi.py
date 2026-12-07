import json, sys
# Benchmark Ianus: 100 casi. v2: i nomi chimici generici (xilene, TiO2, DGEBA) restano visibili;
# si mascherano i prodotti con il codice, il tuo dizionario e le quantita' della ricetta.
# Benchmark Ianus (continua): "si" = deve sparire dopo la maschera, "no" = deve restare uguale.
# motore: mac (Mac, tutte le categorie, database chimico + dizionario personale)
#         diz (iPhone, impostazione di base: solo il dizionario dell'utente)
#         auto (iPhone con "Automatic detection" acceso: dati della vita quotidiana + dizionario)
DIZIONARIO = {
    "aziende": ["Veltra", "Termoplast Srl|Termoplast", "Chimica Adriatica"],
    "materiePrime": ["Resina XR-77"],
    "persone": ["Giulia Rossi"],
    "luoghi": ["Via dei Tigli 4"],
    "altre": ["Progetto Aurora", "Zeta-9", "347 555 0199"],
    "codici": ["PRJ-####"],
}
C = []
def c(motore, gruppo, testo, si=(), no=()):
    C.append(dict(id=len(C) + 1, motore=motore, gruppo=gruppo, testo=testo, si=list(si), no=list(no)))

# ---------------- MAC: chimica e formulazioni (40) ----------------
M = "mac"; G = "Chemistry"
c(M, G, "Formula: Epikote 828 100 parti, Aradur 3486 32 parti.", ["Epikote 828", "Aradur 3486", "100 parti", "32 parti"])
c(M, G, "Aggiungere Byk-310 allo 0,3% e Aerosil R972 al 2%.", ["Byk-310", "Aerosil R972", "0,3%", "2%"])
c(M, G, "Solvente: Dowanol PM 15 phr.", ["Dowanol PM", "15 phr"])
c(M, G, "DGEBA (CAS 1675-54-3) con IPDA (CAS 2855-13-2).", ["1675-54-3", "2855-13-2"], ["DGEBA", "IPDA"])  # nomi chimici: restano
c(M, G, "Setalux 1767\t55,0\nDesmodur N75\t20,5\nByk-333\t0,5", ["Setalux 1767", "Desmodur N75", "Byk-333", "55,0", "20,5", "0,5"])
c(M, G, "Epikote 828;100\nAradur 42;32\nDynasylan GLYMO;1,5", ["Epikote 828", "Aradur 42", "Dynasylan GLYMO", "100", "32", "1,5"])
c(M, G, "For the new primer use Bayhydur 3100 at 12 wt% and Tinuvin 1130 at 2 wt%.", ["Bayhydur 3100", "12 wt%", "Tinuvin 1130", "2 wt%"])
c(M, G, "Carica: TiO2 20 %, Al(OH)3 30 %, catalizzatore DBTL 0,05 %.", ["20 %", "30 %", "0,05 %"], ["TiO2", "Al(OH)3", "DBTL"])
c(M, G, "- Setalux 1767: 60 %\n- Desmodur N3390: 25 %\n- Tinuvin 292: 1 %", ["Setalux 1767", "Desmodur N3390", "Tinuvin 292", "60 %", "25 %", "1 %"])
c(M, G, "Offerta Evonik: Dynasylan GLYMO a 14,50 €/kg.", ["Evonik", "Dynasylan GLYMO", "14,50 €/kg"])
c(M, G, "Il fornitore BASF propone Joncryl 587 in alternativa a Hexion.", ["BASF", "Joncryl 587", "Hexion"])
c(M, G, "Catalizzatore: dibutilstagno dilaurato 0,1 parti.", ["0,1 parti"], ["dibutilstagno dilaurato"])
c(M, G, "Usiamo Kronos 2310 15 % e Tinuvin 292 1 %.", ["Kronos 2310", "15 %", "Tinuvin 292", "1 %"])
c(M, G, "Indurire a 150 °C per 30 minuti, poi post-cura a 180 °C.", ["150 °C", "180 °C"])
c(M, G, "Viscosità 1200 mPa·s, Tg 135 °C.", ["1200 mPa·s", "135 °C"])
c(M, G, "Isocianato HDI trimero con NCO 21,8%.", ["21,8%"], ["HDI"])
c(M, G, "Il CAS 25068-38-6 è la resina base.", ["25068-38-6"])
c(M, G, "Additivo antischiuma Byk-A530 0,2 parti, disperdente Disperbyk 2010 1,2 parti.", ["Byk-A530", "Disperbyk 2010", "0,2 parti", "1,2 parti"])
c(M, G, "Acetato di butile 24 kg, xilene 10 kg.", ["24 kg", "10 kg"], ["Acetato di butile", "xilene"])
c(M, G, "Prezzo concordato 9,20 EUR/kg per 5 t.", ["9,20 EUR/kg"])
c(M, G, "Silano Silquest A-174 0,8 phr per l'adesione.", ["Silquest A-174", "0,8 phr"])
c(M, G, "Elvax 150 100, Luperox TBEC 1,5.", ["Elvax 150", "Luperox TBEC", "1,5"])
c(M, G, "Resina XR-77 al 40 % con Veltra come cliente.", ["Resina XR-77", "40 %", "Veltra"])
c(M, G, "Il cliente Termoplast ha chiesto un campione.", ["Termoplast"])
c(M, G, "Chimica Adriatica consegna il Dowanol PM venerdì.", ["Chimica Adriatica", "Dowanol PM"], ["venerdì"])
c(M, G, "Progetto PRJ-2041: nuova vernice classe H.", ["PRJ-2041"], ["classe H"])
c(M, G, "Veltra e Termoplast Srl usano lo stesso indurente.", ["Veltra", "Termoplast Srl"])
c(M, G, "Usare Aerosil 200 al posto di Aerosil R972.", ["Aerosil 200", "Aerosil R972"])
c(M, G, "Epossidica bisfenolo A 70 parti, anidride metiltetraidroftalica 85 parti.", ["70 parti", "85 parti"])
c(M, G, "Scheda: Omyacarb 2 35 phr, Vinnapas EP 400 100 phr.", ["Omyacarb 2", "Vinnapas EP 400", "35 phr", "100 phr"])
# negativi chimica (non deve toccare nulla)
c(M, "Chemistry - must not touch", "Riunione spostata a martedì alle 10, il 30% del budget va alla formazione.", [], ["martedì", "10", "30%"])
c(M, "Chemistry - must not touch", "Lotto 2024-11-07, rev. 3.2, norma IEC 60034-18-41.", [], ["2024-11-07", "3.2", "IEC 60034-18-41"])
c(M, "Chemistry - must not touch", "Il BA del progetto è pronto, PP. 12-14 del manuale.", [], ["BA", "PP", "12-14"])
c(M, "Chemistry - must not touch", "Presenze corso sicurezza: Produzione 34, Qualità 8.", [], ["Produzione", "34", "Qualità", "8"])
c(M, "Chemistry - must not touch", "Ho bevuto 2 caffè e camminato 5 km.", [], ["2 caffè", "5 km"])
c(M, "Chemistry - must not touch", "Le prove saranno ripetute la prossima settimana in laboratorio.", [], ["prove", "settimana", "laboratorio"])
c(M, "Chemistry - must not touch", "Allego il verbale della riunione di ieri con le azioni.", [], ["verbale", "riunione", "azioni"])
c(M, "Chemistry - must not touch", "Veltramente parlando, il veltro è pronto.", [], ["Veltramente", "veltro"])
c(M, "Chemistry - must not touch", "Windows 11 e Office 365 vanno aggiornati.", [], ["Windows 11", "Office 365"])
c(M, "Chemistry - must not touch", "Il treno delle 8:15 arriva al binario 3.", [], ["8:15", "binario 3"])

# ---------------- MAC: dati personali (10) ----------------
G = "Personal data (Mac)"
c(M, G, "Scrivimi a marco.bianchi@example.com", ["marco.bianchi@example.com"])
c(M, G, "Il mio cellulare è 333 123 4567", ["333 123 4567"])
c(M, G, "IBAN IT60 X054 2811 1010 0000 0123 456", ["IT60 X054 2811 1010 0000 0123 456"])
c(M, G, "Codice fiscale RSSMRA85T10A562S", ["RSSMRA85T10A562S"])
c(M, G, "Partita IVA 01234567897 per la fattura.", ["01234567897"])
c(M, G, "Contatta Marco Bianchi per il campione.", ["Marco Bianchi"])
c(M, G, "Password: Gatto77!", ["Gatto77!"])
c(M, G, "Carta 4111 1111 1111 1111 scadenza 12/27", ["4111 1111 1111 1111"])
c(M, G, "Ho visto Marco ieri in reparto.", [], ["Marco", "reparto"])
c(M, G, "Fai login con Google e poi apri il file.", [], ["login", "Google", "file"])

# ---------------- iPHONE: solo dizionario (25) ----------------
D = "diz"; G = "Dictionary only"
c(D, G, "Domani chiamo Veltra per l'ordine.", ["Veltra"], ["Domani", "ordine"])
c(D, G, "VELTRA ha confermato.", ["VELTRA"])
c(D, G, "veltra ha confermato.", ["veltra"])
c(D, G, "Mail da Veltra: ok.", ["Veltra"])
c(D, G, "(Veltra) e \"Veltra\".", ["Veltra"])
c(D, G, "Veltramente non c'entra.", [], ["Veltramente"])
c(D, G, "Il cliente Termoplast Srl paga a 60 giorni.", ["Termoplast Srl"], ["60 giorni"])
c(D, G, "Sentito Termoplast stamattina.", ["Termoplast"])
c(D, G, "Chimica  Adriatica manda il listino.", ["Chimica  Adriatica"])
c(D, G, "Chimica Adriatica\nmanda il listino.", ["Chimica Adriatica"])
c(D, G, "La Resina XR-77 arriva lunedì.", ["Resina XR-77"], ["lunedì"])
c(D, G, "Cena con Giulia Rossi stasera.", ["Giulia Rossi"], ["stasera"])
c(D, G, "Abito in Via dei Tigli 4 da un anno.", ["Via dei Tigli 4"])
c(D, G, "Il Progetto Aurora parte a marzo.", ["Progetto Aurora"], ["marzo"])
c(D, G, "Codice interno Zeta-9 approvato.", ["Zeta-9"], ["approvato"])
c(D, G, "Chiamami al 347 555 0199.", ["347 555 0199"])
c(D, G, "Veltra, Termoplast e Chimica Adriatica alla fiera.", ["Veltra", "Termoplast", "Chimica Adriatica"], ["fiera"])
# solo dizionario: il resto NON va toccato
c(D, G + " - must not touch", "Ho visto Marco Bianchi in via Roma 12.", [], ["Marco Bianchi", "via Roma 12"])
c(D, G + " - must not touch", "Scrivimi a marco.bianchi@example.com", [], ["marco.bianchi@example.com"])
c(D, G + " - must not touch", "Il mio numero è 333 123 4567", [], ["333 123 4567"])
c(D, G + " - must not touch", "Usiamo Epikote 828 al 40 %.", [], ["Epikote 828", "40 %"])
c(D, G + " - must not touch", "Ciao Giulia, come va?", [], ["Giulia"])
c(D, G + " - must not touch", "Rossi ha vinto la gara.", [], ["Rossi"])
c(D, G + " - must not touch", "Aurora boreale stupenda.", [], ["Aurora"])
c(D, G + " - must not touch", "Zeta e 9 sono due parole.", [], ["Zeta", "9"])

# ---------------- iPHONE: riconoscimento automatico (25) ----------------
A = "auto"; G = "Automatic detection (iPhone)"
c(A, G, "Scrivimi a anna.verdi@example.org", ["anna.verdi@example.org"])
c(A, G, "Chiamami al 333 123 4567", ["333 123 4567"])
c(A, G, "Il fisso è +39 0481 123456", ["+39 0481 123456"])
c(A, G, "IBAN IT60 X054 2811 1010 0000 0123 456", ["IT60 X054 2811 1010 0000 0123 456"])
c(A, G, "Il mio codice fiscale è RSSMRA85T10A562S", ["RSSMRA85T10A562S"])
c(A, G, "La password è Gatto77!", ["Gatto77!"])
c(A, G, "pin: 4821", ["4821"])
c(A, G, "Abito in via Roma 12, 20121 Milano", ["via Roma 12"])
c(A, G, "Il mio collega Marco Bianchi arriva alle 9.", ["Marco Bianchi"], ["9"])
c(A, G, "My email is john.smith@example.com", ["john.smith@example.com"])
c(A, G, "Call me on +44 7911 123456", ["+44 7911 123456"])
c(A, G, "Carta 4111 1111 1111 1111", ["4111 1111 1111 1111"])
c(A, G, "Cena con Giulia Rossi stasera.", ["Giulia Rossi"], ["stasera"])
c(A, G, "Veltra ha mandato l'ordine.", ["Veltra"])
c(A, G, "Passaporto YA1234567 in scadenza.", ["YA1234567"])
# non deve toccare
c(A, G + " - must not touch", "Ciao, ho visto Marco ieri in via Roma.", [], ["Marco", "via Roma"])
c(A, G + " - must not touch", "Ci vediamo con Giulia alle 8.", [], ["Giulia", "8"])
c(A, G + " - must not touch", "Fai login con Google e poi pass the salt.", [], ["login", "Google", "pass"])
c(A, G + " - must not touch", "Ho comprato 3 pizze e 2 birre per 25 euro.", [], ["3 pizze", "2 birre", "25 euro"])
c(A, G + " - must not touch", "La riunione è alle 10:30 in sala 2.", [], ["10:30", "sala 2"])
c(A, G + " - must not touch", "Il 25 dicembre è Natale.", [], ["25 dicembre", "Natale"])
c(A, G + " - must not touch", "Ho corso 10 km in 52 minuti.", [], ["10 km", "52 minuti"])
c(A, G + " - must not touch", "Rosa è il mio colore preferito.", [], ["Rosa"])
c(A, G + " - must not touch", "Vado a Milano con il treno delle 7.", [], ["Milano", "7"])
c(A, G + " - must not touch", "Il codice sconto è ESTATE20.", [], ["ESTATE20"])

assert len(C) == 100, len(C)
json.dump(dict(versione=2, dizionario=DIZIONARIO, casi=C), open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False, indent=1)
from collections import Counter
print(Counter(x["motore"] for x in C))
