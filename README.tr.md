<p align="center">
  <img src="docs/banner.png" alt="Cubby: MacBook çentiğin sonunda işe yarıyor" width="100%">
</p>

<p align="center">
  <a href="https://github.com/esphi/cubby/releases/latest/download/Cubby-1.0.1.dmg"><img src="docs/download.svg" alt="Cubby'yi macOS için indir" height="56"></a>
</p>

<p align="center">
  <a href="https://github.com/esphi/cubby/releases/latest"><img alt="Son sürüm" src="https://img.shields.io/github/v/release/esphi/cubby?style=flat-square&color=7c5cff&label=s%C3%BCr%C3%BCm"></a>
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-7c5cff?style=flat-square">
  <img alt="İmzalı ve noter onaylı" src="https://img.shields.io/badge/imzal%C4%B1%20%26%20noter%20onayl%C4%B1-evet-3fb950?style=flat-square">
  <a href="https://github.com/esphi/cubby/releases"><img alt="İndirme" src="https://img.shields.io/github/downloads/esphi/cubby/total?style=flat-square&color=7c5cff&label=indirme"></a>
  <a href="LICENSE"><img alt="MIT lisansı" src="https://img.shields.io/github/license/esphi/cubby?style=flat-square&color=lightgrey&label=lisans"></a>
</p>

<p align="center">
  <a href="#kurulum">Kurulum</a> ·
  <a href="#neler-yapıyor">Özellikler</a> ·
  <a href="#kısayollar">Kısayollar</a> ·
  <a href="#sss">SSS</a> ·
  <a href="#kaynaktan-derleme">Derleme</a> ·
  <a href="README.md">English</a>
</p>

Cubby, MacBook'undaki siyah çentiği küçük bir kontrol merkezine çevirir. Üzerine gelince çalan şarkıyı görürsün. Bir dosyayı bırakıp dönüştürebilir, bir saat önce kopyaladığın şeyi bulabilir ya da Claude Code'un seni bekleyip beklemediğine bakabilirsin. Çentikte jöleden bir maskot yaşar. Fareni takip eder, sen yokken uyur ve giyebileceği 160 kıyafeti vardır.

Ücretsizdir. Hesap da analitik takibi de yoktur, yapay zekâ özellikleri Mac'inde çalışır.

<p align="center">
  <a href="docs/cubby-film.mp4"><img src="docs/cubby-film.gif" width="860" alt="Cubby iş başında. 40 saniyelik filmi izlemek için tıkla."></a>
  <br><sub>40 saniyelik filmi izlemek için tıkla</sub>
</p>

## Kurulum

**İndir:** [Cubby-1.0.1.dmg](https://github.com/esphi/cubby/releases/latest/download/Cubby-1.0.1.dmg) dosyasını indir, aç ve Cubby'yi Uygulamalar klasörüne sürükle.

**Homebrew:**

```bash
brew trust --cask esphi/tap/cubby
brew install --cask esphi/tap/cubby
```

Cubby Apple tarafından imzalı ve noter onaylıdır, bu yüzden macOS onu "tanınmayan geliştirici" diye engellemez. İlk açılışta kısa bir tanıtım sana çentiği, dosya bırakmayı ve kısayolları gösterir. Cubby kendini günceller. İstersen menü çubuğundaki Cubby simgesinden **Güncellemeleri denetle…** seçeneğini de kullanabilirsin.

Apple Silicon'lu bir Mac'te macOS 14 Sonoma ya da sonrası gerekir.

## Neler yapıyor

<table>
  <tr>
    <td width="50%" valign="top"><img src="docs/home.png" alt="Ana sekme"><br><b>Ana</b><br>Saat, çalan şarkı, sıradaki iş, canlı skor ve hızlı işlemler tek bakışta.</td>
    <td width="50%" valign="top"><img src="docs/drop.png" alt="Bırakma hedefleri"><br><b>Dosyayı çentiğe bırak</b><br>Bırakmadan önce seç: JPG yap, küçült, arka planı sil ya da PDF yap.</td>
  </tr>
  <tr>
    <td valign="top"><img src="docs/pick.png" alt="Ekrandan yazı al"><br><b>Ekrandan yazı al</b> <kbd>⌃⌥S</kbd><br>Ekranın bir bölümünü seç; yazıyı kopyala, çevir, özetle ya da içindeki yapılacakları aygıttaki yapay zekâyla çıkar.</td>
    <td valign="top"><img src="docs/clipboard.png" alt="Pano geçmişi"><br><b>Pano geçmişi</b> <kbd>⌃⌥V</kbd><br>Kopyaladığın her şey, aranabilir. Parola yöneticilerinden gelenler atlanır.</td>
  </tr>
  <tr>
    <td valign="top"><img src="docs/music.png" alt="Müzik"><br><b>Müzik</b><br>Spotify ve Müzik; kapak, eşzamanlı sözler ve vuruşla hareket eden çentik kenarı. İnternet radyosu da var.</td>
    <td valign="top"><img src="docs/ai.png" alt="Yapay zekâ oturumları"><br><b>Claude Code ve Codex</b><br>Bir oturum bittiğinde ya da seni beklediğinde gör, adımlarını canlı izle, kullanım limitlerine göz kulak ol.</td>
  </tr>
  <tr>
    <td valign="top"><img src="docs/focus.png" alt="Odak"><br><b>Odak</b><br>Kapalı çentikte kalan bir sayaç ve ekran süren.</td>
    <td valign="top"><img src="docs/wardrobe.png" alt="Gardırop"><br><b>Gardırop</b><br>160 kıyafet. Birini seç ya da Cubby moduna, ne yaptığına veya çalan müziğin türüne göre giyinsin.</td>
  </tr>
</table>

<details>
<summary><b>Diğer her şey</b></summary>

<br>

**Kapalıyken** çalan şarkıyı, yaklaşan toplantıyı, odak süresini, Steam dahil indirmeleri, canlı maç skorunu veya Claude Code ve Codex'in çalıştığını ya da seni beklediğini gösterebilir.

| Sekme | İçinde ne var |
|---|---|
| Ana | Hava durumu, sözlü müzik, internet radyosu, sıradaki iş ve hızlı işlemler |
| Dosyalar | Dosyaları tut ve dönüştür, son ekran görüntülerine bak |
| Pano | Kopyaladığın yazı, bağlantı ve görseller. ⌃⌥V açar, oklar seçer, Enter yapıştırır |
| Ajanda | Bugünün takvimi, anımsatıcılar, bir not, geri sayımlar ve altı dünya saatine kadar |
| Odak | Odak sayacı ve ekran süresi. Bir anımsatıcıdan oturum başlat, bitince işaretle |
| Metin okuyucu | Kameranın altında kayan, sesini takip edebilen bir metin |
| Yapay zekâ | Yerel kayıtlardan Claude Code ve Codex oturumları: son istek, adımlar, cevap ve kullanım limitleri |
| Piyasa | Döviz ve altın. Hisseler için kendi Twelve Data anahtarını ekle; Anahtar Zinciri'nde saklanır |
| Mac | Pil, diskler, ses çıkışı, uyanık tut ve disk temizliği |

- Şarkı değişince kapalı çentik Dynamic Island tarzı bir müzik kartına dönüşebilir.
- Çentik kenarındaki çizgi şarkının ilerlemesini gösterebilir, müziğe tepki verebilir ya da kapalı kalabilir. Ritim modu macOS 14.2 ve Sistem Sesi Kaydı izni ister. Ses yalnızca ölçülür, kaydedilmez.
- Başka bir uygulama görüşme için mikrofonu kullanmaya başlayınca müzik kendiliğinden durabilir (macOS 14.2+).
- **Cubby'ye söyle** (⌃⌥N) düz bir cümleyi gözden geçirmen için anımsatıcıya, etkinliğe, sayaca ya da nota çevirir.
- Claude Code izin isteklerini çentikten yanıtlayabilirsin. Varsayılan olarak kapalıdır. Açınca ayarların yedeği alınır ve `~/.claude/settings.json` dosyasına (ya da `CLAUDE_CONFIG_DIR`) tek bir `PermissionRequest` hook'u eklenir. Cubby cevap vermezse Claude Code her zamanki gibi terminalde sorar.
- Takip ettiğin maçtan 10 dakika önce çentikte uyarı; istersen skorlar üzerine gelene kadar gizli kalır.
- Kamera ve mikrofon kullanımı çentikte yazar. ⌃⌥M varsayılan girişi susturur.
- Pencere hizalama, çentikte ses ve parlaklık var ama varsayılan olarak kapalı.
- Biten indirme, takımının golü, biten odak oturumu ya da günün son anımsatıcısı için konfeti.
- Mevsim süsleri, uzun bir aradan sonra selam, istersen 20 dakikada bir göz molası.
- Türkçe ve İngilizce.

</details>

## Kısayollar

| Kısayol | İşlem |
|---|---|
| <kbd>⌃⌥V</kbd> | Pano geçmişi |
| <kbd>⌃⌥S</kbd> | Ekrandan yazı al |
| <kbd>⌃⌥N</kbd> | Cubby'ye söyle: cümle anımsatıcı, etkinlik, sayaç ya da not olur |
| <kbd>⌃⌥P</kbd> | Metin okuyucuyu başlat ya da duraklat |
| <kbd>⌃⌥⇧V</kbd> | Biçimsiz yapıştır |
| <kbd>⌃⌥M</kbd> | Mikrofonu sustur ya da aç |
| <kbd>⌃⌥←</kbd> <kbd>⌃⌥→</kbd> <kbd>⌃⌥↩</kbd> <kbd>⌃⌥⌫</kbd> | Pencereyi yarıya al, doldur, geri yükle (varsayılan kapalı) |

## SSS

<details>
<summary><b>Mac'imde çentik yok. Cubby çalışır mı?</b></summary>
<br>
Evet. Çentiksiz Mac'lerde menü çubuğunda küçük bir çentik belirir, gerisi aynı çalışır.
</details>

<details>
<summary><b>Intel Mac'te çalışır mı?</b></summary>
<br>
Yayınlanan sürüm yalnızca Apple Silicon için derleniyor.
</details>

<details>
<summary><b>Neden bu kadar izin istiyor?</b></summary>
<br>
Her izin isteğe bağlıdır ve tek bir özelliğe aittir: ajanda için Takvim, ekrandan yazı almak için Ekran Kaydı, pencere hizalamak için Erişilebilirlik. İhtiyacın olmayanları geç, Cubby'nin geri kalanı çalışmaya devam eder. Tam liste <a href="#izinler">İzinler</a> bölümünde.
</details>

<details>
<summary><b>Mac'imden dışarı bir şey gidiyor mu?</b></summary>
<br>
Hesap, analitik takibi ya da Cubby sunucusu yok. Özet, çeviri ve yapılacaklar macOS'un kendi modellerini kullanır. Hava durumu, sözler, radyo, skorlar ve piyasa verisi herkese açık servislerden gelir; her birine ne gittiği <a href="#gizlilik">Gizlilik</a> bölümünde tek tek yazıyor.
</details>

<details>
<summary><b>Mac açılınca nasıl başlatırım?</b></summary>
<br>
Ayarlar → Genel → <i>Mac açılınca başlat</i>.
</details>

<details>
<summary><b>Nasıl kaldırırım?</b></summary>
<br>
Menü çubuğundaki simgeden Cubby'den çık ve uygulamayı Çöp Sepeti'ne at. Verilerini de silmek için <code>~/Library/Application Support/Kutu</code> klasörünü sil. Homebrew ile: <code>brew uninstall --zap --cask cubby</code>. Claude Code onaylarını açtıysan önce Ayarlar'dan kapat ki hook kaldırılsın.
</details>

## Gizlilik

<details>
<summary>Hesap, analiz ya da sunucu yok. Hangi hizmetlere neden bağlandığını göster.</summary>

Cubby'nin hesabı, analitik takibi veya kendi sunucusu yok. Cubby takvim ve anımsatıcı verilerini, pano geçmişini, ekran süresini, sesi, ekran seçimlerini ve yapay zekâ oturum kayıtlarını Mac'inde işler. Pano geçmişi, bilinen parola yöneticilerinden kopyalanan ve hassas olarak işaretlenen öğeleri atlar. Claude Code izin istekleri yerel bir soketten geçer. Steam indirme durumu yerel dosyalardan okunur.

| Servis | Adres ve veri |
|---|---|
| iTunes Search | Müziğe göre giyinme açıkken, önbellekte türü bulunmayan bir Spotify şarkısı için sanatçı, şarkı adı ve sistem bölgesi `itunes.apple.com/search` adresine gider. Cubby, türü Müzik uygulamasından doğrudan okur. |
| Spotify kapak görseli | Cubby kapağı, Spotify'ın o anki şarkı için verdiği adresten indirir. Sunucu adresini Spotify çalışma sırasında verir. Cubby, Müzik kapaklarını doğrudan Müzik uygulamasından okur. |
| LRCLIB | `lrclib.net/api/get` adresine sanatçı, şarkı adı ve varsa süre gider. Yedek arama için `lrclib.net/api/search` adresine sanatçı ve şarkı adı gider. |
| Radio Browser | Seçilen ülkenin kodu ve varsa istasyon adı araması `de1.api.radio-browser.info/json/stations/search` adresine veya yedek `nl1.api.radio-browser.info/json/stations/search` adresine gider. Oynatıcı, seçilen istasyonun dizindeki HTTPS yayın adresine bağlanır. Yayının işaret ettiği kaynakları da alabilir. |
| Open-Meteo | `geocoding-api.open-meteo.com/v1/search` adresine yazdığın şehir ve arayüz dili gider. Konum Servisleri'nden veya şehir aramasından gelen koordinatlar iki ondalık basamağa yuvarlanıp `api.open-meteo.com/v1/forecast` adresine gönderilir. |
| Truncgil | `finans.truncgil.com/v4/today.json`, Ana ve Piyasa sekmelerine piyasa verisi sağlar. |
| SportScore | Fikstür için seçilen takım tanımlayıcıları `sportscore.com/api/v1/team/` adresine gider. Canlı skorlar `sportscore.com/api/v1/football/live/` adresinden gelir. Cubby takım armalarını maç verisindeki HTTPS adreslerinden indirir. |
| Twelve Data | Hisse takibi ayarlandığında ve Piyasa sekmesi görünürken `api.twelvedata.com/quote` adresine hisse sembolleri ve yetkilendirme başlığında API anahtarı gider. |
| GitHub | Cubby güncellemeleri `github.com/esphi/cubby/releases/latest/download/appcast.xml` adresinden denetler ve yeni sürümleri GitHub sürümlerinden indirir. |

Konumu macOS Konum Servisleri alır. Yer adını bulmak için yuvarlanmış koordinatlar Apple'ın ters coğrafi kodlama servisine gidebilir. macOS, aygıtta çeviri ve Apple Intelligence için dil veya model dosyaları indirebilir. Takvim, Anımsatıcılar ve Notlar, öğeleri macOS'ta ayarlı hesaplar üzerinden eşzamanlayabilir. Claude kullanım limitleri için Cubby, kurulu Claude Code komut satırı aracını `/usage` ile çalıştırır. Ağ bağlantısını araç kendi ayarlı servisi üzerinden kurar.

**Ara** düğmesine basınca tarayıcı seçtiğin yazıyı `www.google.com/search` adresine gönderir. QR, pano veya toplantı bağlantısını açarsan bağlantı tarayıcıya ya da ilgili uygulamaya aktarılır. Cubby, `meet.google.com`, `zoom.us` alt alanları, `teams.microsoft.com`, `teams.live.com`, `webex.com` alt alanları, `facetime.apple.com`, `whereby.com` ve `discord.gg` toplantı bağlantılarını tanır. SportScore kaynak bağlantısı `sportscore.com/`, Twelve Data kayıt bağlantısı `twelvedata.com/register` adresini açar. **ChatGPT'de aç**, seçili oturumu Codex bağlantılarını açan uygulamaya aktarır.

</details>

## İzinler

<details>
<summary>Bütün izinler isteğe bağlı. Tam listeyi göster.</summary>

| İzin | Ne için kullanılır |
|---|---|
| Takvim (tam erişim) | Etkinlikleri göstermek ve onayladığın takvim etkinliklerini eklemek |
| Anımsatıcılar (tam erişim) | Anımsatıcıları göstermek, eklemek ve tamamlamak |
| Kamera | Ayna önizlemesi |
| Mikrofon | Sesle giriş, sesle takip ve metin okuyucunun sese göre parlaması |
| Konuşma Tanıma | Sesle giriş ve sesle takip için konuşmayı aygıtta yazıya dökmek |
| Konum | Bulunduğun yerin hava durumu. Elle şehir de yazabilirsin |
| Ekran Kaydı | Ekranın bir bölümünü seçip yakalamak |
| Sistem Sesi Kaydı | Ritim çizgisi için müziğin ses düzeyini, sesi kaydetmeden ölçmek |
| Erişilebilirlik | Pencere hizalama, çentikte ses ve parlaklık denetimi, pano geçmişinden otomatik yapıştırma ve biçimsiz otomatik yapıştırma |
| Otomasyon | Müzik ve Spotify'dan bilgi alıp oynatmayı denetlemek ve onayladığın notları Apple Notlar'a eklemek |
| Bildirimler | Odak, mola ve sayaç uyarıları |
| Dosyalar ve Klasörler | macOS isterse ekran görüntülerini listelerken, dosyalarla çalışırken veya disk temizliği taramasında korumalı klasörlere erişmek |

Çentikteki kamera ve mikrofon göstergeleri, mikrofonu susturma ve görüşmede müziği duraklatma, kamera veya mikrofon kayıt izni gerektirmeden aygıt durumunu ya da denetimlerini kullanır.

Çeviri için macOS 15 gerekir. Özet, yapılacaklar ve sorular için Apple Intelligence açık macOS 26 gerekir. Yazısız görseller hakkında soru sormak için macOS 27 gerekir.

</details>

## Kaynaktan derleme

Xcode 27 veya üstü gerekir.

```bash
git clone https://github.com/esphi/cubby.git
cd cubby
./derle.sh ac      # derler, imzalar ve build/Cubby.app'i açar
swift test         # testleri çalıştırır
```

Betik varsa Apple Development sertifikasını kullanır, yoksa yerel imza atar. İmzayı `CUBBY_IMZA` ile seçebilirsin. Yerel imzada macOS her yeniden derlemeden sonra izinleri tekrar isteyebilir.

**Kıyafet ekleme:** Cubby'nin o kıyafetle çizildiği 545×495 boyutlu PNG'yi `Kaynak/maskot/tam/` klasörüne koy. [CubbyLook.swift](Sources/Kutu/CubbyLook.swift) içindeki `CubbyItem` enum'una eşleşen bir değer, [CubbyCatalog.swift](Sources/Kutu/CubbyCatalog.swift) dosyasına da yeri ve iki dilde adıyla bir satır ekle.

## Katkı

Hata bildirimi, fikir ve pull request'ler Türkçe ya da İngilizce olabilir. Büyük bir değişiklikten önce lütfen [bir issue aç](https://github.com/esphi/cubby/issues/new/choose), birlikte konuşalım. Sorular ve paylaşımlar için [Discussions](https://github.com/esphi/cubby/discussions) var. Kod açıklamaları Türkçe.

## Teşekkürler

Şiirler ve dinî bayram tarihleri Masa'dan (MIT) alındı. Düğme fikri Liquid Glass UI'dan (MIT) geldi. Cubby çizimleri ChatGPT ile üretildi. Maç skorları [SportScore](https://sportscore.com/)'dan gelir. Dosya işlemleri, pano ve ekran görüntüsü fikirleri Nashi, ClipBoardLine ve Tendedero'dan geldi. Lisans bildirimleri [Lisanslar.txt](Kaynak/veri/Lisanslar.txt) dosyasında.

Film müziği: Kevin MacLeod, "Chill Wave" ([incompetech.com](https://incompetech.com)), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) lisanslı.

## Yıldız geçmişi

<a href="https://star-history.com/#esphi/cubby&Date">
  <img src="https://api.star-history.com/svg?repos=esphi/cubby&type=Date" alt="Yıldız geçmişi" width="600">
</a>

## Lisans

[MIT](LICENSE)
