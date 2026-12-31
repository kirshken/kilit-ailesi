import Foundation

/// Türkiye dışındaki ülkelerin büyük şehirleri. Listede olmayan yerler Apple'ın haritasında aranır.
public enum WorldCities {
    /// Her satır `ad[=yerel ad],enlem,boylam`. Yerel ad Arapça ve Urduca arayüzde gösterilir.
    private static let raw: [String: String] = [
        "SA": "Riyadh=الرياض,24.71,46.68;Makkah=مكة المكرمة,21.42,39.83;Madinah=المدينة المنورة,24.47,39.61;Jeddah=جدة,21.54,39.17;Dammam=الدمام,26.42,50.09;Taif=الطائف,21.28,40.42;Tabuk=تبوك,28.38,36.57;Buraydah=بريدة,26.33,43.97;Hail=حائل,27.52,41.69;Abha=أبها,18.22,42.50;Najran=نجران,17.49,44.13;Jazan=جازان,16.89,42.55;Yanbu=ينبع,24.09,38.06;Hofuf=الهفوف,25.38,49.59;Jubail=الجبيل,27.00,49.66",
        "AE": "Dubai=دبي,25.20,55.27;Abu Dhabi=أبوظبي,24.45,54.38;Sharjah=الشارقة,25.35,55.41;Al Ain=العين,24.21,55.74;Ajman=عجمان,25.41,55.44;Ras Al Khaimah=رأس الخيمة,25.79,55.94;Fujairah=الفجيرة,25.13,56.33;Umm Al Quwain=أم القيوين,25.56,55.55",
        "KW": "Kuwait City=مدينة الكويت,29.38,47.98;Al Ahmadi=الأحمدي,29.08,48.08;Al Jahra=الجهراء,29.34,47.66",
        "QA": "Doha=الدوحة,25.29,51.53;Al Wakrah=الوكرة,25.17,51.60;Al Khor=الخور,25.68,51.50",
        "BH": "Manama=المنامة,26.23,50.58;Muharraq=المحرق,26.26,50.61;Riffa=الرفاع,26.13,50.56",
        "OM": "Muscat=مسقط,23.59,58.41;Salalah=صلالة,17.02,54.09;Sohar=صحار,24.36,56.75;Nizwa=نزوى,22.93,57.53;Sur=صور,22.57,59.53",
        "YE": "Sanaa=صنعاء,15.37,44.19;Aden=عدن,12.79,45.02;Taiz=تعز,13.58,44.02;Hodeidah=الحديدة,14.80,42.95;Ibb=إب,13.97,44.18;Mukalla=المكلا,14.54,49.12",
        "IQ": "Baghdad=بغداد,33.32,44.37;Basra=البصرة,30.51,47.78;Mosul=الموصل,36.34,43.13;Erbil=أربيل,36.19,44.01;Kirkuk=كركوك,35.47,44.39;Najaf=النجف,32.00,44.33;Karbala=كربلاء,32.62,44.02;Sulaymaniyah=السليمانية,35.56,45.43;Ramadi=الرمادي,33.42,43.30",
        "JO": "Amman=عمّان,31.95,35.93;Zarqa=الزرقاء,32.07,36.09;Irbid=إربد,32.55,35.85;Aqaba=العقبة,29.53,35.01;Madaba=مادبا,31.72,35.79",
        "LB": "Beirut=بيروت,33.89,35.50;Tripoli=طرابلس,34.44,35.84;Sidon=صيدا,33.56,35.37;Tyre=صور,33.27,35.20;Baalbek=بعلبك,34.01,36.21",
        "PS": "Jerusalem=القدس,31.78,35.23;Gaza=غزة,31.50,34.47;Hebron=الخليل,31.53,35.10;Nablus=نابلس,32.22,35.26;Ramallah=رام الله,31.90,35.20;Jenin=جنين,32.46,35.30;Khan Yunis=خان يونس,31.35,34.31",
        "SY": "Damascus=دمشق,33.51,36.29;Aleppo=حلب,36.20,37.16;Homs=حمص,34.73,36.71;Hama=حماة,35.13,36.75;Latakia=اللاذقية,35.52,35.79;Deir ez-Zor=دير الزور,35.34,40.14;Idlib=إدلب,35.93,36.63;Raqqa=الرقة,35.95,39.01;Daraa=درعا,32.62,36.10",
        "EG": "Cairo=القاهرة,30.04,31.24;Alexandria=الإسكندرية,31.20,29.92;Giza=الجيزة,30.01,31.21;Port Said=بورسعيد,31.26,32.30;Suez=السويس,29.97,32.53;Luxor=الأقصر,25.69,32.64;Aswan=أسوان,24.09,32.90;Mansoura=المنصورة,31.04,31.38;Tanta=طنطا,30.79,31.00;Asyut=أسيوط,27.18,31.18;Ismailia=الإسماعيلية,30.60,32.27;Faiyum=الفيوم,29.31,30.84;Zagazig=الزقازيق,30.59,31.50;Hurghada=الغردقة,27.26,33.81;Minya=المنيا,28.11,30.75;Sohag=سوهاج,26.56,31.69",
        "SD": "Khartoum=الخرطوم,15.50,32.56;Omdurman=أم درمان,15.65,32.48;Port Sudan=بورتسودان,19.62,37.22;Kassala=كسلا,15.45,36.40;Nyala=نيالا,12.05,24.88;El Obeid=الأبيض,13.18,30.22",
        "LY": "Tripoli=طرابلس,32.89,13.19;Benghazi=بنغازي,32.12,20.07;Misrata=مصراتة,32.38,15.09;Sabha=سبها,27.04,14.43;Tobruk=طبرق,32.08,23.96",
        "TN": "Tunis=تونس,36.81,10.18;Sfax=صفاقس,34.74,10.76;Sousse=سوسة,35.83,10.64;Kairouan=القيروان,35.68,10.10;Bizerte=بنزرت,37.27,9.87;Gabès=قابس,33.88,10.10;Gafsa=قفصة,34.43,8.78",
        "DZ": "Algiers=الجزائر,36.75,3.06;Oran=وهران,35.70,-0.64;Constantine=قسنطينة,36.37,6.61;Annaba=عنابة,36.90,7.77;Blida=البليدة,36.47,2.83;Batna=باتنة,35.56,6.17;Sétif=سطيف,36.19,5.41;Tlemcen=تلمسان,34.88,-1.32;Béjaïa=بجاية,36.75,5.06;Biskra=بسكرة,34.85,5.73;Ouargla=ورقلة,31.95,5.33",
        "MA": "Casablanca=الدار البيضاء,33.57,-7.59;Rabat=الرباط,34.02,-6.84;Fès=فاس,34.03,-5.00;Marrakech=مراكش,31.63,-7.99;Tanger=طنجة,35.77,-5.80;Agadir=أكادير,30.42,-9.60;Meknès=مكناس,33.89,-5.55;Oujda=وجدة,34.68,-1.91;Tétouan=تطوان,35.58,-5.37;Kénitra=القنيطرة,34.26,-6.58;Laâyoune=العيون,27.15,-13.20",
        "PK": "Karachi=کراچی,24.86,67.01;Lahore=لاہور,31.55,74.34;Islamabad=اسلام آباد,33.69,73.05;Rawalpindi=راولپنڈی,33.60,73.05;Faisalabad=فیصل آباد,31.42,73.08;Multan=ملتان,30.20,71.47;Peshawar=پشاور,34.01,71.58;Quetta=کوئٹہ,30.18,67.00;Hyderabad=حیدرآباد,25.39,68.37;Gujranwala=گوجرانوالہ,32.16,74.19;Sialkot=سیالکوٹ,32.49,74.53;Bahawalpur=بہاولپور,29.39,71.68;Sargodha=سرگودھا,32.08,72.67;Sukkur=سکھر,27.70,68.86;Abbottabad=ایبٹ آباد,34.15,73.21",
        "IN": "Delhi,28.65,77.23;Mumbai,19.08,72.88;Hyderabad,17.39,78.49;Bengaluru,12.97,77.59;Kolkata,22.57,88.36;Chennai,13.08,80.27;Lucknow,26.85,80.95;Ahmedabad,23.02,72.57;Pune,18.52,73.86;Srinagar,34.08,74.80;Bhopal,23.26,77.41;Patna,25.61,85.14;Kozhikode,11.25,75.78;Aligarh,27.88,78.08;Jaipur,26.91,75.79;Surat,21.17,72.83;Kanpur,26.45,80.33;Aurangabad,19.88,75.34;Meerut,28.98,77.71;Guwahati,26.14,91.74",
        "BD": "Dhaka,23.81,90.41;Chittagong,22.36,91.78;Khulna,22.85,89.54;Rajshahi,24.37,88.60;Sylhet,24.89,91.87;Rangpur,25.74,89.28;Barishal,22.70,90.37;Mymensingh,24.75,90.41;Comilla,23.46,91.18",
        "AF": "Kabul,34.53,69.17;Herat,34.35,62.20;Kandahar,31.61,65.71;Mazar-i-Sharif,36.71,67.11;Jalalabad,34.43,70.45;Kunduz,36.73,68.86;Ghazni,33.55,68.42",
        "LK": "Colombo,6.93,79.86;Kandy,7.29,80.64;Galle,6.05,80.22;Jaffna,9.67,80.01;Batticaloa,7.72,81.70",
        "IR": "Tehran,35.69,51.39;Mashhad,36.30,59.61;Isfahan,32.65,51.67;Shiraz,29.59,52.58;Tabriz,38.08,46.29;Qom,34.64,50.88;Ahvaz,31.32,48.67;Urmia,37.55,45.07;Zahedan,29.50,60.86",
        "ID": "Jakarta,-6.20,106.82;Surabaya,-7.26,112.75;Bandung,-6.91,107.61;Medan,3.59,98.67;Semarang,-6.99,110.42;Makassar,-5.15,119.43;Palembang,-2.98,104.76;Yogyakarta,-7.80,110.37;Banda Aceh,5.55,95.32;Padang,-0.95,100.35;Pekanbaru,0.51,101.45;Banjarmasin,-3.32,114.59;Balikpapan,-1.27,116.83;Pontianak,-0.03,109.34;Denpasar,-8.65,115.22;Mataram,-8.58,116.12;Manado,1.47,124.84;Malang,-7.98,112.63;Surakarta,-7.57,110.82;Bogor,-6.60,106.80;Bandar Lampung,-5.43,105.26;Samarinda,-0.50,117.15;Ambon,-3.70,128.18;Jayapura,-2.53,140.72",
        "MY": "Kuala Lumpur,3.14,101.69;George Town,5.41,100.34;Johor Bahru,1.49,103.74;Shah Alam,3.07,101.52;Kota Bharu,6.13,102.24;Kuala Terengganu,5.33,103.14;Kuantan,3.81,103.33;Melaka,2.19,102.25;Ipoh,4.60,101.08;Alor Setar,6.12,100.37;Seremban,2.73,101.94;Kota Kinabalu,5.98,116.07;Kuching,1.55,110.34;Putrajaya,2.93,101.69",
        "SG": "Singapore,1.35,103.82",
        "BN": "Bandar Seri Begawan,4.90,114.94",
        "CN": "北京,39.90,116.40;上海,31.23,121.47;西安,34.34,108.94;银川,38.49,106.23;兰州,36.06,103.83;西宁,36.62,101.78;乌鲁木齐,43.83,87.62;喀什,39.47,75.99;广州,23.13,113.26;昆明,25.04,102.71;郑州,34.75,113.63",
        "DE": "Berlin,52.52,13.40;Hamburg,53.55,9.99;München,48.14,11.58;Köln,50.94,6.96;Frankfurt am Main,50.11,8.68;Stuttgart,48.78,9.18;Düsseldorf,51.23,6.78;Dortmund,51.51,7.47;Essen,51.46,7.01;Duisburg,51.43,6.76;Bremen,53.08,8.80;Hannover,52.37,9.73;Nürnberg,49.45,11.08;Mannheim,49.49,8.47;Leipzig,51.34,12.37;Dresden,51.05,13.74;Bielefeld,52.02,8.53;Augsburg,48.37,10.90;Karlsruhe,49.01,8.40;Ulm,48.40,9.99",
        "FR": "Paris,48.86,2.35;Marseille,43.30,5.37;Lyon,45.76,4.84;Toulouse,43.60,1.44;Nice,43.70,7.27;Strasbourg,48.57,7.75;Lille,50.63,3.06;Bordeaux,44.84,-0.58;Montpellier,43.61,3.88;Nantes,47.22,-1.55;Rennes,48.11,-1.68;Grenoble,45.19,5.72;Mulhouse,47.75,7.34;Saint-Étienne,45.44,4.39;Rouen,49.44,1.10",
        "NL": "Amsterdam,52.37,4.90;Rotterdam,51.92,4.48;Den Haag,52.08,4.31;Utrecht,52.09,5.12;Eindhoven,51.44,5.48;Tilburg,51.56,5.09;Arnhem,51.98,5.90;Enschede,52.22,6.89;Groningen,53.22,6.57;Deventer,52.26,6.16",
        "BE": "Brussel,50.85,4.35;Antwerpen,51.22,4.40;Gent,51.05,3.72;Liège,50.63,5.57;Charleroi,50.41,4.44;Genk,50.97,5.50;Mechelen,51.03,4.48",
        "AT": "Wien,48.21,16.37;Graz,47.07,15.44;Linz,48.31,14.29;Salzburg,47.80,13.05;Innsbruck,47.27,11.39;Bregenz,47.50,9.75;Klagenfurt,46.62,14.31",
        "CH": "Zürich,47.38,8.54;Genève,46.20,6.14;Basel,47.56,7.59;Bern,46.95,7.45;Lausanne,46.52,6.63;Luzern,47.05,8.31;Winterthur,47.50,8.72;St. Gallen,47.42,9.38",
        "GB": "London,51.51,-0.13;Birmingham,52.48,-1.90;Manchester,53.48,-2.24;Bradford,53.80,-1.75;Leeds,53.80,-1.55;Glasgow,55.86,-4.25;Leicester,52.64,-1.13;Luton,51.88,-0.42;Sheffield,53.38,-1.47;Liverpool,53.41,-2.98;Cardiff,51.48,-3.18;Edinburgh,55.95,-3.19;Bristol,51.45,-2.59;Nottingham,52.95,-1.15;Blackburn,53.75,-2.48;Belfast,54.60,-5.93",
        "IE": "Dublin,53.35,-6.26;Cork,51.90,-8.47;Galway,53.27,-9.05;Limerick,52.66,-8.63",
        "SE": "Stockholm,59.33,18.07;Göteborg,57.71,11.97;Malmö,55.60,13.00;Uppsala,59.86,17.64;Västerås,59.61,16.55;Örebro,59.27,15.21;Linköping,58.41,15.62;Helsingborg,56.05,12.70",
        "NO": "Oslo,59.91,10.75;Bergen,60.39,5.32;Trondheim,63.43,10.40;Stavanger,58.97,5.73;Drammen,59.74,10.20;Kristiansand,58.15,8.00",
        "DK": "København,55.68,12.57;Aarhus,56.16,10.20;Odense,55.40,10.39;Aalborg,57.05,9.92;Esbjerg,55.48,8.46",
        "FI": "Helsinki,60.17,24.94;Espoo,60.21,24.66;Tampere,61.50,23.76;Turku,60.45,22.27;Oulu,65.01,25.47",
        "IT": "Roma,41.90,12.50;Milano,45.46,9.19;Torino,45.07,7.69;Napoli,40.85,14.27;Bologna,44.49,11.34;Brescia,45.54,10.22;Firenze,43.77,11.26;Genova,44.41,8.93;Palermo,38.12,13.36;Venezia,45.44,12.32",
        "ES": "Madrid,40.42,-3.70;Barcelona,41.39,2.17;Valencia,39.47,-0.38;Sevilla,37.39,-5.98;Málaga,36.72,-4.42;Granada,37.18,-3.60;Córdoba,37.89,-4.78;Murcia,37.99,-1.13;Almería,36.84,-2.46;Zaragoza,41.65,-0.89;Bilbao,43.26,-2.93;Ceuta,35.89,-5.32;Melilla,35.29,-2.94",
        "BA": "Sarajevo,43.86,18.41;Tuzla,44.54,18.67;Zenica,44.20,17.91;Mostar,43.34,17.81;Bihać,44.82,15.87;Banja Luka,44.77,17.19;Travnik,44.23,17.67",
        "AL": "Tiranë,41.33,19.82;Durrës,41.32,19.45;Shkodër,42.07,19.51;Vlorë,40.47,19.49;Elbasan,41.11,20.08",
        "XK": "Prishtinë,42.66,21.17;Prizren,42.21,20.74;Pejë,42.66,20.29;Gjakovë,42.38,20.43;Mitrovicë,42.89,20.87;Gjilan,42.46,21.47",
        "MK": "Skopje,42.00,21.43;Tetovo,42.01,20.97;Gostivar,41.80,20.91;Kumanovo,42.13,21.72;Ohrid,41.12,20.80;Bitola,41.03,21.33",
        "BG": "София,42.70,23.32;Пловдив,42.14,24.75;Варна,43.21,27.91;Бургас,42.50,27.47;Кърджали,41.64,25.37;Разград,43.53,26.52;Шумен,43.27,26.92",
        "GR": "Αθήνα,37.98,23.73;Θεσσαλονίκη,40.64,22.94;Κομοτηνή,41.12,25.40;Ξάνθη,41.13,24.89;Αλεξανδρούπολη,40.85,25.87;Ρόδος,36.43,28.22",
        "RO": "București,44.43,26.10;Constanța,44.17,28.63;Cluj-Napoca,46.77,23.59;Iași,47.16,27.59;Timișoara,45.75,21.23",
        "CY": "Lefkoşa,35.18,33.36;Girne,35.34,33.32;Gazimağusa,35.12,33.94;Güzelyurt,35.20,32.99;Limassol,34.68,33.04;Larnaca,34.92,33.63",
        "AZ": "Bakı,40.41,49.87;Gəncə,40.68,46.36;Sumqayıt,40.59,49.67;Naxçıvan,39.21,45.41;Lənkəran,38.75,48.85;Şəki,41.19,47.17;Mingəçevir,40.76,47.06",
        "RU": "Москва,55.76,37.62;Санкт-Петербург,59.94,30.31;Казань,55.80,49.11;Уфа,54.74,55.97;Грозный,43.32,45.69;Махачкала,42.98,47.50;Набережные Челны,55.74,52.40;Нальчик,43.49,43.62;Екатеринбург,56.84,60.61;Новосибирск,55.03,82.92;Челябинск,55.16,61.40;Астрахань,46.35,48.04",
        "KZ": "Алматы,43.24,76.89;Астана,51.17,71.43;Шымкент,42.34,69.59;Түркістан,43.30,68.27;Қарағанды,49.80,73.10;Ақтөбе,50.28,57.17;Атырау,47.10,51.92;Тараз,42.90,71.37",
        "UZ": "Toshkent,41.30,69.24;Samarqand,39.65,66.96;Buxoro,39.77,64.42;Namangan,41.00,71.67;Andijon,40.78,72.34;Farg‘ona,40.39,71.78;Xiva,41.38,60.36;Nukus,42.46,59.60;Termiz,37.22,67.28",
        "KG": "Бишкек,42.87,74.59;Ош,40.51,72.80;Жалал-Абад,40.93,73.00;Каракол,42.49,78.39",
        "TJ": "Душанбе,38.56,68.77;Хуҷанд,40.28,69.62;Бохтар,37.84,68.78;Кӯлоб,37.91,69.78",
        "TM": "Aşgabat,37.95,58.38;Türkmenabat,39.07,63.58;Daşoguz,41.84,59.97;Mary,37.60,61.83",
        "US": "New York,40.71,-74.01;Los Angeles,34.05,-118.24;Chicago,41.88,-87.63;Houston,29.76,-95.37;Dallas,32.78,-96.80;Dearborn,42.32,-83.18;Detroit,42.33,-83.05;Philadelphia,39.95,-75.17;Paterson,40.92,-74.17;Washington,38.91,-77.04;Boston,42.36,-71.06;Atlanta,33.75,-84.39;Miami,25.76,-80.19;Minneapolis,44.98,-93.27;San Francisco,37.77,-122.42;San Diego,32.72,-117.16;Seattle,47.61,-122.33;Phoenix,33.45,-112.07;Denver,39.74,-104.99;Orlando,28.54,-81.38;Columbus,39.96,-83.00;Cleveland,41.50,-81.69;St. Louis,38.63,-90.20;Las Vegas,36.17,-115.14",
        "CA": "Toronto,43.65,-79.38;Montréal,45.50,-73.57;Vancouver,49.28,-123.12;Calgary,51.05,-114.07;Edmonton,53.55,-113.49;Ottawa,45.42,-75.70;Mississauga,43.59,-79.64;Winnipeg,49.90,-97.14;Québec,46.81,-71.21;Hamilton,43.26,-79.87;London,42.98,-81.25;Halifax,44.65,-63.58",
        "MX": "Ciudad de México,19.43,-99.13;Guadalajara,20.67,-103.35;Monterrey,25.69,-100.32;Puebla,19.04,-98.21;Tijuana,32.51,-117.04",
        "AR": "Buenos Aires,-34.60,-58.38;Córdoba,-31.42,-64.18;Rosario,-32.95,-60.65;Mendoza,-32.89,-68.84",
        "CO": "Bogotá,4.71,-74.07;Medellín,6.24,-75.58;Cali,3.45,-76.53;Barranquilla,10.97,-74.80;Maicao,11.38,-72.24",
        "BR": "São Paulo,-23.55,-46.63;Rio de Janeiro,-22.91,-43.17;Brasília,-15.79,-47.88;Curitiba,-25.43,-49.27;Foz do Iguaçu,-25.55,-54.59",
        "AU": "Sydney,-33.87,151.21;Melbourne,-37.81,144.96;Brisbane,-27.47,153.03;Perth,-31.95,115.86;Adelaide,-34.93,138.60;Canberra,-35.28,149.13;Gold Coast,-28.02,153.40",
        "NZ": "Auckland,-36.85,174.76;Wellington,-41.29,174.78;Christchurch,-43.53,172.64;Hamilton,-37.79,175.28",
        "JP": "東京,35.68,139.69;大阪,34.69,135.50;名古屋,35.18,136.91;神戸,34.69,135.20;福岡,33.59,130.40",
        "NG": "Lagos,6.52,3.38;Kano,12.00,8.52;Abuja,9.06,7.49;Kaduna,10.52,7.44;Ibadan,7.38,3.95;Maiduguri,11.83,13.15;Sokoto,13.06,5.24;Ilorin,8.50,4.55",
        "SN": "Dakar,14.72,-17.47;Touba,14.86,-15.88;Thiès,14.79,-16.93;Kaolack,14.15,-16.07;Saint-Louis,16.03,-16.49",
        "ML": "Bamako,12.64,-8.00;Sikasso,11.32,-5.67;Mopti,14.49,-4.18;Kayes,14.45,-11.44",
        "SO": "Mogadishu=مقديشو,2.05,45.32;Hargeisa=هرجيسا,9.56,44.06;Kismayo=كيسمايو,-0.36,42.55;Bosaso=بوصاصو,11.28,49.18",
        "ET": "Addis Ababa,9.03,38.74;Dire Dawa,9.59,41.87;Harar,9.31,42.12;Jimma,7.67,36.83",
        "KE": "Nairobi,-1.29,36.82;Mombasa,-4.04,39.67;Kisumu,-0.09,34.77;Garissa,-0.45,39.64",
        "TZ": "Dar es Salaam,-6.79,39.21;Zanzibar,-6.17,39.20;Dodoma,-6.16,35.75;Tanga,-5.07,39.10",
        "ZA": "Cape Town,-33.92,18.42;Johannesburg,-26.20,28.05;Durban,-29.86,31.03;Pretoria,-25.75,28.19",
    ]

    /// Listesi olan ülkeler (ISO 3166), Türkiye dahil.
    public static let countries: [String] = ["TR"] + raw.keys.sorted()

    /// Ülkenin şehirleri. Ülke listede yoksa boş döner.
    public static func cities(in country: String, language: String) -> [PrayerLocation] {
        let list = country == "TR" ? TurkeyProvinces.all : parse(country, native: language.hasPrefix("ar") || language.hasPrefix("ur"))
        let locale = Locale(identifier: country == "TR" ? "tr_TR" : language)
        return list.sorted { $0.name.compare($1.name, locale: locale) == .orderedAscending }
    }

    private static func parse(_ country: String, native: Bool) -> [PrayerLocation] {
        (raw[country] ?? "").split(separator: ";").compactMap { item in
            let parts = item.split(separator: ",")
            guard parts.count == 3, let latitude = Double(parts[1]), let longitude = Double(parts[2]) else { return nil }
            let names = parts[0].split(separator: "=")
            let name = native ? names.last : names.first
            return name.map { PrayerLocation(name: String($0), latitude: latitude, longitude: longitude, countryCode: country) }
        }
    }
}
