# R-Ders ile 15 dakikalık uygulama

**Ortanca iyileşme süresi 30 gün mü?** Aynı örneği menüden ve R koduyla çözün. Sonuçları karşılaştırın ve sınıfta nasıl yorumlayacağınızı tartışın.

## İlk 3 dakika · Veriyi inceleyin

Karşılama ekranında **İST377 · Uygulama 1** paketini açın. **Örnek 1** içinde sekiz iyileşme süresi bulunuyor. İlk adımdaki **Analizi başlat** düğmesine basıp seçili değişkeni kontrol edin. Tamam ile Keşfet analizini çalıştırın. Kutu grafiğinde 200 günlük gözlemi bulun. Shapiro–Wilk testinde yaklaşık *p* = 0,003 görmelisiniz.

Öğrencilere sorun. Bu gözlem ortalamayı ve ortancayı nasıl etkiler? Farkların simetrik olduğunu varsaymak makul mü?

## Sonraki 6 dakika · Aynı hesabı iki yoldan yapın

Aynı örnekteki tek örneklem Wilcoxon testini çalıştırın. Test değeri 30, alternatif iki yönlü. Dersin SPSS sütunu süreklilik düzeltmesiz normal yaklaşımı, R sütunu bu örnekte kesin hesabı kullanıyor.

**R kodu** sekmesini açın. Aşağıdaki satırları yapıştırıp birlikte seçin ve **Ctrl+Enter** tuşlarına basın. Düzenleyicide yalnızca bu kod varsa **Çalıştır** düğmesini de kullanabilirsiniz.

```r
gun <- c(10, 65, 27, 34, 66, 40, 36, 200)
median(gun)
shapiro.test(gun)
wilcox.test(gun, mu = 30, alternative = "two.sided",
            exact = FALSE, correct = FALSE)
wilcox.test(gun, mu = 30, exact = TRUE)
```

Örneklem ortancası **38 gün**, pozitif sıralar toplamı **30**, asimptotik **p ≈ 0,093**, kesin **p ≈ 0,109**. İki yöntem de bu örnekte aynı karara götürüyor. Aynı kodu masaüstü R'da da deneyebilirsiniz. Sonuçlar farklıysa ilk olarak kesin hesaplama ve süreklilik düzeltmesi seçeneklerini karşılaştırın.

%5 düzeyinde sıfır hipotezini reddetmek için yeterli kanıt yok. Bu sonuç ortancanın 30 gün olduğunu kanıtlamaz. İşaretli sıralar testini ortanca açısından yorumlamak simetri varsayımına dayanır. Örnekteki çarpıklığı dikkate alarak işaret testinin neyi sınadığını tartışın.

## Son 6 dakika · Teslimi deneyin

1. Görünüm ayarlarından çıktı stilini APA olarak seçin. Menü çubuğu kapalıysa Menüler düğmesiyle açın. **Dosya → Çıktıyı dışa aktar → Word (.docx)** yoluyla raporu indirin. Menüden üretilen tabloyu ve başlıklarını kontrol edin.
2. **Dosya → Kaydet (.rders)** ile projeyi indirin. İndirilen dosyayı yeniden açarak veriyi, çıktı tablosunu ve düzenleyicideki kodu kontrol edin. Tek başına konsol çıktısını saklamak istiyorsanız rapora ayrıca ekleyin.
3. Öğrenciden iki cümle isteyin. Hangi hesaplama seçeneğini kullandı? Bulgusundan hangi sonuca varabilir?

**Pilot geri bildirimi** · Hangi adımda yardım gerekti? Kendi dersinizde hangi tabloyu veya terimi değiştirirdiniz? Bir sonraki derste bu aracı kullanmanız için ne eksik?

Pilot sırasında örnek veri kullanın. Geri bildirim için tarayıcı, takıldığınız adım ve gözlediğiniz sonucu yazmanız yeterli.
