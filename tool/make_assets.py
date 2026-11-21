"""Write sample Medicare files. Facts in the app come only from these files."""
import json
import sqlite3
from pathlib import Path

root = Path(__file__).resolve().parents[1] / "assets" / "data"
root.mkdir(parents=True, exist_ok=True)

patients = [
    {
        "id": "p001",
        "name": "Margaret Chen",
        "zip": "98101",
        "cluster": "seattle",
        "planId": "plan-aarp-rx",
        "conditions": "Type 2 diabetes\nHigh blood pressure\nHigh cholesterol",
        "prescriptions": "Metformin\nLisinopril\nAtorvastatin\nGlipizide",
        "synthetic": True,
    },
    {
        "id": "p002",
        "name": "James Okonkwo",
        "zip": "80202",
        "cluster": "denver",
        "planId": "plan-aarp-rx",
        "conditions": "Atrial fibrillation\nOsteoarthritis of the knee",
        "prescriptions": "Warfarin\nMeloxicam\nGabapentin",
        "synthetic": True,
    },
    {
        "id": "p003",
        "name": "Rosa Alvarez",
        "zip": "33101",
        "cluster": "miami",
        "planId": "plan-aarp-rx",
        "conditions": "Hypothyroidism\nOsteoporosis\nAcid reflux",
        "prescriptions": "Levothyroxine\nAlendronate\nPantoprazole",
        "synthetic": True,
    },
]
(root / "patients.json").write_text(json.dumps(patients, indent=2) + "\n")

faqs = [
    ("what-is-medicare", "What Medicare is", ["what is medicare", "what's medicare", "whats medicare"],
     "Medicare is health insurance from the federal government. Most people get it at age 65. It has parts. Each part helps pay for different kinds of care."),
    ("part-a", "Part A", ["part a", "hospital stay"],
     "Part A helps pay for a hospital stay, skilled nursing after a hospital stay, hospice, and some home health care. I do not have a Part A deductible in this sample. Call 1-800-MEDICARE or check your plan."),
    ("part-b", "Part B", ["part b", "doctor visits"],
     "Part B helps pay for doctor visits, outpatient care, and some preventive care. I do not have a Part B premium or deductible in this sample. Call 1-800-MEDICARE or check your plan."),
    ("part-c", "Part C", ["part c", "medicare advantage", "advantage plan"],
     "Part C is also called Medicare Advantage. It is a private plan that bundles Part A and Part B, and it often includes Part D. This sample does not have Advantage premiums or networks. Call 1-800-MEDICARE or check the plan."),
    ("part-d", "Part D", ["part d", "drug coverage", "prescription drug plan"],
     "Part D helps pay for prescription drugs. You get it through a private plan. This demo uses a sample Part D plan called AARP Medicare Rx Preferred."),
    ("original-vs-advantage", "Original and Advantage", ["original medicare"],
     "Original Medicare is Part A and Part B from the government. You can add a Part D drug plan, and some people add a Medigap policy. Medicare Advantage is a private plan that takes the place of Original Medicare for covered care. I do not have a recommendation for which one fits you."),
    ("enroll-part-b", "How to enroll in Part B", ["enroll in part b", "sign up for part b"],
     "I do not have the steps to sign up for Part B in this sample. Signing up is not the same thing as what Part B pays for. Call Social Security or 1-800-MEDICARE and ask them to walk you through enrollment."),
    ("enroll-when", "When to enroll", ["when do i enroll", "sign up for medicare", "initial enrollment"],
     "The first chance to sign up for Medicare is around your 65th birthday. The window is the three months before your birthday month, your birthday month, and the three months after. There are later chances if you miss that window. I do not have your dates. Call 1-800-MEDICARE."),
    ("qualify", "Who qualifies", ["do i qualify", "eligible for medicare", "eligibility"],
     "Most people qualify at 65 if they, or a spouse, worked and paid Medicare taxes long enough. Some people qualify earlier because of a disability, ALS, or permanent kidney failure. I do not have your work history. Call Social Security or 1-800-MEDICARE."),
    ("extra-help", "Extra Help", ["extra help", "low income subsidy"],
     "Extra Help is a program that can lower Part D drug costs for people with limited income and savings. I do not have your income in this sample, so I cannot say if you qualify. Apply through Social Security or ask 1-800-MEDICARE."),
    ("medigap", "Medigap", ["medigap", "medicare supplement"],
     "Medigap is extra insurance from a private company. It can help pay costs that Original Medicare does not pay, such as some deductibles and coinsurance. It is not the same as Medicare Advantage. I do not have Medigap prices in this sample."),
    ("coverage-gap", "Coverage gap", ["coverage gap", "donut hole"],
     "The old Part D coverage gap, sometimes called the donut hole, is not how this sample describes a dollar limit for this year. I do not have this year's out-of-pocket number in the file. Call 1-800-MEDICARE or check your plan."),
    ("not-covered", "What is not covered", ["not cover", "does not cover"],
     "Original Medicare does not pay for long-term custodial care, most dental care, most eyeglasses, or most hearing aids. It also does not cover everything in full. You can still owe a deductible, coinsurance, or a copay. I do not have your bill."),
    ("dental", "Dental", ["dental"],
     "Original Medicare does not pay for routine dental care, such as cleanings, fillings, or dentures. Some Medicare Advantage plans offer dental as an extra. I do not have that extra in this sample. Check the plan."),
    ("vision", "Vision", ["vision", "eyeglasses"],
     "Original Medicare does not pay for routine eye exams for glasses, or for the glasses themselves. It can help pay for some eye care when it is tied to an illness, such as cataract surgery. I do not have your exam in the file."),
    ("hearing", "Hearing", ["hearing aid", "hearing aids"],
     "Original Medicare does not pay for hearing aids or exams to fit them. It can help pay for a hearing exam your doctor orders for a medical reason. I do not have a hearing-aid price in this sample."),
    ("skilled-nursing", "Skilled nursing", ["skilled nursing"],
     "Part A can help pay for a short stay in a skilled nursing facility after a qualifying hospital stay, when you need skilled care such as nursing or therapy. I do not have a day count or a deductible for you in this sample. Call 1-800-MEDICARE."),
    ("nursing-home", "Nursing home", ["nursing home", "custodial", "long-term care"],
     "Medicare does not pay for long-term custodial care, such as help with bathing and dressing over a long time in a nursing home. A short skilled stay after a hospital stay is different, and Part A may help with that. I do not have your stay in the file."),
    ("hospice", "Hospice", ["hospice"],
     "Part A can help pay for hospice if a doctor says you have a terminal illness and you choose comfort care instead of curative care. I do not have your doctor's note in this sample. Call 1-800-MEDICARE or the hospice."),
    ("home-health", "Home health", ["home health", "home care"],
     "Medicare can help pay for part-time skilled home health care when a doctor orders it and you are homebound. It does not pay for round-the-clock home help or for someone to do chores only. I do not have an order for you in the file."),
    ("preventive", "Preventive care", ["preventive", "screening", "mammogram", "colonoscopy"],
     "Part B helps pay for many preventive services, such as a yearly wellness visit and certain screenings and vaccines, when the doctor accepts Medicare. I do not have a list of every screening in this sample. Ask the office or call 1-800-MEDICARE."),
    ("wellness-visit", "Wellness visit", ["wellness visit", "annual wellness", "welcome to medicare"],
     "The Welcome to Medicare visit and the yearly wellness visit are check-ins to plan your care. They are not a full head-to-toe physical. Part B helps pay for them when the doctor accepts Medicare. I do not have your appointment in the file."),
    ("late-penalty", "Late penalty", ["late penalty", "late enrollment"],
     "If you delay Part B without other coverage that Medicare counts, the premium can go up by 10 percent for each full 12-month period you waited. Part D can have a penalty too. I do not have your penalty amount. Call 1-800-MEDICARE."),
    ("aep", "Fall open enrollment", ["open enrollment", "annual enrollment"],
     "Each fall, from October 15 through December 7, you can join, switch, or drop a Medicare Advantage plan or a Part D plan. Changes start January 1. I do not have your current enrollment in this sample."),
    ("ma-oep", "Advantage open enrollment", ["advantage open enrollment"],
     "From January 1 through March 31, if you are already in a Medicare Advantage plan, you can switch to another Advantage plan or return to Original Medicare. I do not have your plan choice in the file."),
    ("special-enrollment", "Special enrollment", ["special enrollment", "still working"],
     "If you or a spouse are still working and have group health coverage, you may be able to delay Part B and sign up later without a penalty. I do not have your job or your insurance card in this sample. Call 1-800-MEDICARE before you drop coverage."),
    ("observation", "Observation", ["observation"],
     "A hospital can keep you under observation, which is outpatient, even if you stay overnight. That is not the same as an inpatient admission. It can change what Part A pays and whether a later skilled nursing stay is covered. Ask the hospital if you are inpatient."),
    ("ambulance", "Ambulance", ["ambulance"],
     "Part B can help pay for an ambulance when other transport would endanger your health and the trip is medically necessary. I do not have a copay for you in this sample. Call 1-800-MEDICARE if a bill looks wrong."),
    ("mental-health", "Mental health", ["mental health", "therapy", "counseling"],
     "Part B can help pay for outpatient mental health care, such as visits with a psychiatrist or therapist who accepts Medicare. Part A can help if you are admitted to a hospital for mental health care. I do not have your copay in this sample."),
    ("dme", "Equipment", ["walker", "wheelchair", "oxygen"],
     "Part B can help pay for durable medical equipment, such as a walker, wheelchair, or home oxygen, when a doctor orders it and the supplier is enrolled in Medicare. I do not have a rental price in this sample."),
    ("insulin", "Insulin", ["insulin"],
     "Covered insulin under Medicare has a monthly cap set in law. I do not have your plan's insulin price, and I will not guess it. Check the plan's formulary or call 1-800-MEDICARE."),
    ("surgery", "Surgery", ["surgery"],
     "Inpatient surgery is usually billed under Part A. Outpatient surgery is usually billed under Part B. I do not have a facility fee or a surgeon's fee in this sample. Ask the hospital which setting they plan to use."),
    ("stroke-rehab", "Stroke rehab", ["stroke rehab", "cover stroke"],
     "Part A can help pay for stroke rehab in a hospital or a skilled nursing facility after a hospital stay, when the care is skilled. Part B can help pay for outpatient therapy. I do not have your benefit details. This is not emergency advice."),
    ("appeal", "Appeals", ["appeal", "denied"],
     "If Medicare or your plan denies a service, you can appeal. The denial letter should say how and by when. I do not have your letter in this sample. Follow the dates on that letter or call 1-800-MEDICARE."),
    ("prior-auth", "Prior authorization", ["prior authorization", "prior auth"],
     "Some private plans must approve a service or a drug before they pay. That is called prior authorization. Original Medicare uses it less often. I do not have your plan's rules in this sample. Ask the plan before the visit."),
    ("dual", "Medicare and Medicaid", ["medicaid", "dual eligible"],
     "Some people have both Medicare and Medicaid. Medicaid can help pay Medicare premiums and costs that Medicare does not pay. I do not know if you have Medicaid. Ask your state Medicaid office or 1-800-MEDICARE."),
    ("assignment", "Doctors who accept Medicare", ["assignment", "accept medicare"],
     "A doctor who accepts assignment agrees to Medicare's approved amount. You can still owe coinsurance. A doctor who has opted out of Medicare can bill you privately. Ask the office before you go. I do not have a participation flag on every sample card."),
    ("helpline", "Phone number", ["1-800-medicare", "phone number"],
     "The Medicare helpline is 1-800-MEDICARE, which is 1-800-633-4227. It is open all day, every day. TTY is 1-877-486-2048. This app is a sample and cannot see your record."),
]
(root / "faq.json").write_text(json.dumps([
    {"id": i, "title": t, "keywords": k, "answer": a} for i, t, k, a in faqs
], indent=2) + "\n")

plans = [{
    "id": "plan-aarp-rx",
    "name": "AARP Medicare Rx Preferred",
    "kind": "Sample Part D plan",
    "premium": None,
    "deductible": None,
    "note": "This is a sample plan in the demo files, not a live quote.",
}]
(root / "plans.json").write_text(json.dumps(plans, indent=2) + "\n")

# name, tier, sample 30-day fill or None, aliases
raw_drugs = [
    ("Metformin", 1, 4, ["glucophage"]),
    ("Glipizide", 2, 12, ["glucotrol"]),
    ("Glimepiride", 1, 6, ["amaryl"]),
    ("Glyburide", 1, 6, []),
    ("Sitagliptin", 3, 48, ["januvia"]),
    ("Linagliptin", 3, 50, ["tradjenta"]),
    ("Pioglitazone", 2, 16, ["actos"]),
    ("Empagliflozin", 3, 70, ["jardiance"]),
    ("Dapagliflozin", 3, 60, ["farxiga"]),
    ("Canagliflozin", 3, 65, ["invokana"]),
    ("Semaglutide", 4, None, ["ozempic", "wegovy"]),
    ("Insulin glargine", 3, 35, ["lantus"]),
    ("Insulin lispro", 3, 35, ["humalog"]),
    ("Lisinopril", 1, 5, ["prinivil", "zestril"]),
    ("Enalapril", 1, 6, []),
    ("Ramipril", 1, 6, ["altace"]),
    ("Losartan", 1, 6, ["cozaar"]),
    ("Valsartan", 2, 16, ["diovan"]),
    ("Amlodipine", 1, 5, ["norvasc"]),
    ("Metoprolol", 1, 5, ["lopressor"]),
    ("Carvedilol", 2, 12, ["coreg"]),
    ("Atenolol", 1, 5, []),
    ("Hydrochlorothiazide", 1, 4, ["hctz"]),
    ("Furosemide", 1, 4, ["lasix"]),
    ("Spironolactone", 1, 6, []),
    ("Atorvastatin", 1, 6, ["lipitor"]),
    ("Simvastatin", 1, 5, ["zocor"]),
    ("Rosuvastatin", 2, 18, ["crestor"]),
    ("Pravastatin", 1, 8, []),
    ("Ezetimibe", 2, 18, ["zetia"]),
    ("Warfarin", 1, 6, ["coumadin"]),
    ("Apixaban", 3, 75, ["eliquis"]),
    ("Rivaroxaban", 3, 70, ["xarelto"]),
    ("Clopidogrel", 2, 16, ["plavix"]),
    ("Meloxicam", 2, 15, ["mobic"]),
    ("Ibuprofen", 1, 4, []),
    ("Gabapentin", 2, 18, ["neurontin"]),
    ("Tramadol", 2, 14, []),
    ("Allopurinol", 1, 6, []),
    ("Levothyroxine", 1, 5, ["synthroid"]),
    ("Alendronate", 2, 20, ["fosamax"]),
    ("Pantoprazole", 2, 14, ["protonix"]),
    ("Omeprazole", 1, 6, ["prilosec"]),
    ("Famotidine", 1, 5, ["pepcid"]),
    ("Sertraline", 1, 8, ["zoloft"]),
    ("Fluoxetine", 1, 6, ["prozac"]),
    ("Escitalopram", 2, 14, ["lexapro"]),
    ("Duloxetine", 2, 20, ["cymbalta"]),
    ("Bupropion", 2, 18, ["wellbutrin"]),
    ("Donepezil", 2, 22, ["aricept"]),
    ("Albuterol", 2, 20, ["ventolin"]),
    ("Tiotropium", 3, 55, ["spiriva"]),
    ("Montelukast", 2, 16, ["singulair"]),
    ("Prednisone", 1, 5, []),
    ("Amoxicillin", 1, 6, []),
    ("Azithromycin", 1, 8, ["zithromax"]),
    ("Doxycycline", 1, 8, []),
    ("Tamsulosin", 2, 14, ["flomax"]),
    ("Latanoprost", 2, 16, ["xalatan"]),
    ("Potassium chloride", 1, 6, []),
    ("Methotrexate", 2, 16, []),
    ("Anastrozole", 2, 20, []),
    ("Tamoxifen", 2, 18, []),
    ("Fentanyl patch", 4, None, ["duragesic"]),
    ("Digoxin", 1, 8, []),
    ("Isosorbide", 2, 12, []),
    ("Clonidine", 1, 7, []),
    ("Nifedipine", 2, 14, []),
    ("Propranolol", 1, 6, []),
    ("Fenofibrate", 2, 16, []),
    ("Naproxen", 1, 6, []),
    ("Cyclobenzaprine", 2, 12, []),
    ("Memantine", 3, 40, ["namenda"]),
    ("Fluticasone", 2, 18, []),
    ("Ondansetron", 2, 16, ["zofran"]),
    ("Finasteride", 2, 12, []),
    ("Oxybutynin", 2, 12, []),
    ("Folic acid", 1, 4, []),
    ("Hydroxychloroquine", 2, 18, []),
    ("Letrozole", 2, 20, []),
    ("Cephalexin", 1, 6, ["keflex"]),
    ("Ciprofloxacin", 1, 8, ["cipro"]),
    ("Risedronate", 2, 22, []),
    ("Olmesartan", 2, 18, ["benicar"]),
    ("Benazepril", 1, 6, []),
    ("Hydralazine", 1, 8, []),
    ("Colchicine", 2, 20, []),
    ("Diltiazem", 2, 12, []),
]
formulary = []
prices = []
for name, tier, fill, aliases in raw_drugs:
    formulary.append({"name": name, "tier": tier, "form": "30-day sample fill", "aliases": aliases})
    prices.append({"name": name, "sampleFill": fill, "note": "Sample file price, not a pharmacy quote."})
(root / "formulary_sample.json").write_text(json.dumps(formulary, indent=2) + "\n")
(root / "prices.json").write_text(json.dumps(prices, indent=2) + "\n")

cities = {
    "seattle": ("Seattle", "98101", 47.61, -122.33),
    "denver": ("Denver", "80202", 39.75, -104.99),
    "miami": ("Miami", "33101", 25.77, -80.19),
    "dallas": ("Dallas", "75201", 32.79, -96.80),
    "phoenix": ("Phoenix", "85004", 33.45, -112.07),
}
roster = {
    "seattle": [
        ("Helen Cho", "Internal Medicine", "internal medicine", "Harbor Paper Clinic", "410 Pine St", ["Type 2 diabetes", "High blood pressure", "High cholesterol"]),
        ("David Okada", "Cardiology", "cardiology", "Sound Heart Clinic", "88 Union St", ["High blood pressure", "High cholesterol", "Atrial fibrillation"]),
        ("Priya Shah", "Endocrinology", "endocrinology", "Cedar Sugar Clinic", "1200 1st Ave", ["Type 2 diabetes", "Hypothyroidism"]),
        ("Marcus Hale", "Radiology", "radiology", "Rain Image Center", "500 Madison St", []),
        ("Ruth Pell", "Orthopedic Surgery", "orthopedic surgery", "Knee and Bone Studio", "200 Westlake Ave", ["Osteoarthritis of the knee"]),
        ("Omar Diaz", "Dentistry", "dentistry", "Bell Smile Office", "77 Yesler Way", []),
        ("June Harp", "Pathology", "pathology", "Lab Lane Partners", "900 Stewart St", []),
        ("Ellen Voss", "Family Medicine", "family medicine", "Pioneer Family Clinic", "310 Pike St", ["Type 2 diabetes", "Acid reflux"]),
    ],
    "denver": [
        ("James Ito", "Internal Medicine", "internal medicine", "Platte Internal", "1600 Wynkoop St", ["Type 2 diabetes", "High blood pressure"]),
        ("Clara Mensah", "Cardiology", "cardiology", "Front Range Heart", "1801 California St", ["Atrial fibrillation", "High blood pressure"]),
        ("Noah Feldman", "Endocrinology", "endocrinology", "Mile High Endocrine", "555 17th St", ["Type 2 diabetes", "Hypothyroidism"]),
        ("Rita Solano", "Radiology", "radiology", "Peak Image Studio", "1401 Lawrence St", []),
        ("Ben Carter", "Orthopedic Surgery", "orthopedic surgery", "Larimer Bone Clinic", "1900 16th St", ["Osteoarthritis of the knee"]),
        ("Amina Yusuf", "Dentistry", "dentistry", "LoDo Smile Office", "1624 Market St", []),
        ("Paul Greene", "Pathology", "pathology", "Cherry Creek Lab", "200 Colfax Ave", []),
        ("Lucy Hart", "Family Medicine", "family medicine", "Capitol Family Clinic", "303 E 17th Ave", ["COPD"]),
    ],
    "miami": [
        ("Carmen Vega", "Internal Medicine", "internal medicine", "Biscayne Internal", "100 SE 2nd St", ["Hypothyroidism", "Acid reflux"]),
        ("Andre Paul", "Cardiology", "cardiology", "Bay Heart Office", "200 S Biscayne Blvd", ["Atrial fibrillation"]),
        ("Mei Lin", "Endocrinology", "endocrinology", "Coral Endocrine", "150 SE 2nd Ave", ["Hypothyroidism", "Osteoporosis"]),
        ("Jorge Salas", "Radiology", "radiology", "Tide Image Center", "80 SW 8th St", []),
        ("Helen Brooks", "Orthopedic Surgery", "orthopedic surgery", "Brickell Bone Clinic", "444 Brickell Ave", ["Osteoarthritis of the knee"]),
        ("Luis Ortega", "Dentistry", "dentistry", "Flagler Smile Office", "220 E Flagler St", []),
        ("Nina Kapoor", "Pathology", "pathology", "Bay Lab Partners", "300 Biscayne Blvd Way", []),
        ("Samira Cole", "Family Medicine", "family medicine", "Riverwalk Family", "88 SE 1st St", ["Acid reflux"]),
    ],
    "dallas": [
        ("Walter Briggs", "Internal Medicine", "internal medicine", "Elm Internal", "1401 Elm St", ["Type 2 diabetes"]),
        ("Anita Desai", "Cardiology", "cardiology", "Trinity Heart", "1601 Elm St", ["Atrial fibrillation"]),
        ("Chris Romero", "Endocrinology", "endocrinology", "Dallas Endocrine", "1700 Pacific Ave", ["Type 2 diabetes"]),
        ("Paige Nguyen", "Radiology", "radiology", "Prairie Image Center", "1999 Bryan St", []),
        ("Owen Blake", "Orthopedic Surgery", "orthopedic surgery", "Main Street Bone", "1201 Main St", ["Osteoarthritis of the knee"]),
        ("Farah Qureshi", "Dentistry", "dentistry", "Commerce Smile Office", "400 S Record St", []),
        ("Theo Marsh", "Pathology", "pathology", "Dealey Lab", "500 S Ervay St", []),
        ("Gina Holt", "Family Medicine", "family medicine", "Akard Family Clinic", "700 N Pearl St", ["COPD"]),
    ],
    "phoenix": [
        ("Elena Cruz", "Internal Medicine", "internal medicine", "Copper Internal", "1 N Central Ave", ["Type 2 diabetes", "High blood pressure"]),
        ("Mark Adelayo", "Cardiology", "cardiology", "Sonoran Heart", "201 E Washington St", ["Atrial fibrillation"]),
        ("Sophie Grant", "Endocrinology", "endocrinology", "Desert Endocrine", "303 N Central Ave", ["Type 2 diabetes", "Osteoporosis"]),
        ("Victor Lang", "Radiology", "radiology", "Cactus Image Center", "101 N 1st Ave", []),
        ("Heidi Moss", "Orthopedic Surgery", "orthopedic surgery", "Monroe Bone Clinic", "111 W Monroe St", ["Osteoarthritis of the knee"]),
        ("Jamal Peters", "Dentistry", "dentistry", "Adams Smile Office", "230 E Adams St", []),
        ("Irene Cho", "Pathology", "pathology", "Valley Lab Partners", "320 E Van Buren St", []),
        ("Bobbi Lane", "Family Medicine", "family medicine", "Encanto Family", "400 W Van Buren St", ["Acid reflux"]),
    ],
}
providers = []
for cluster, seeds in roster.items():
    city, zip_code, lat, lng = cities[cluster]
    for index, seed in enumerate(seeds):
        name, specialty, key, clinic, street, conditions = seed
        providers.append({
            "id": f"{cluster}-{index + 1}",
            "name": name,
            "specialty": specialty,
            "specialtyKey": key,
            "city": city,
            "cluster": cluster,
            "zip": zip_code,
            "clinic": clinic,
            "address": f"{street}, {city}",
            "conditions": conditions,
            "lat": lat + index * 0.008,
            "lng": lng + index * 0.006,
        })
(root / "providers.json").write_text(json.dumps(providers, indent=2) + "\n")

db_path = root / "medicare.db"
if db_path.exists():
    db_path.unlink()
conn = sqlite3.connect(db_path)
conn.execute(
    """CREATE TABLE clinicians (
        id TEXT PRIMARY KEY,
        name TEXT,
        specialty TEXT,
        specialty_key TEXT,
        city TEXT,
        cluster TEXT,
        zip TEXT,
        clinic TEXT,
        address TEXT,
        conditions TEXT,
        lat REAL,
        lng REAL
    )"""
)
conn.executemany(
    "INSERT INTO clinicians VALUES (?,?,?,?,?,?,?,?,?,?,?,?)",
    [
        (p["id"], p["name"], p["specialty"], p["specialtyKey"], p["city"], p["cluster"], p["zip"], p["clinic"], p["address"], "\n".join(p["conditions"]), p["lat"], p["lng"])
        for p in providers
    ],
)
conn.commit()
conn.close()
print(f"faqs={len(faqs)} drugs={len(formulary)} clinicians={len(providers)}")
