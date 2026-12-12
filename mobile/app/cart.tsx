import React, { useState } from "react";
import { router } from "expo-router";
import { Text, View } from "react-native";
import { C } from "../constants/theme";
import { Button, Card, EmptyState, ErrorBox, Field, Screen, SectionTitle, TopBar } from "../components/ui";
import { createMobileOrder, formatMoney, readableError } from "../lib/api";
import { useAuth } from "../providers/auth-provider";
import { useCart } from "../providers/cart-provider";

export default function CartScreen() {
  const { user } = useAuth();
  const { lines, count, subtotal, setQuantity, remove, clear } = useCart();
  const [note, setNote] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [success, setSuccess] = useState("");

  async function checkout() {
    if (!user) {
      router.push("/login");
      return;
    }
    if (!lines.length) return;
    setBusy(true); setError(""); setSuccess("");
    try {
      const result = await createMobileOrder({
        items: lines.map((line) => ({ type: line.type, id: line.id, quantity: line.quantity })),
        customerNote: note
      });
      setSuccess("تم استلام طلبك " + result.order_number + " بنجاح. الفاتورة مسودة وتنتظر مراجعة فريق حُلول وإصدارها.");
      clear();
      setNote("");
    } catch (e) {
      setError(readableError(e));
    } finally { setBusy(false); }
  }

  return (
    <Screen scroll contentStyle={{ padding: 20, paddingTop: 13, paddingBottom: 35, gap: 15 }}>
      <TopBar title="سلة المشتريات" subtitle={count + " عنصر في السلة"} back={() => router.back()} />
      {success ? (
        <Card style={{ alignItems: "center", gap: 12, borderColor: C.success }}>
          <Text style={{ color: C.success, fontSize: 25, fontWeight: "900" }}>✓</Text>
          <Text style={{ color: C.text, fontSize: 15, fontWeight: "900", textAlign: "center" }}>تم استلام طلبك</Text>
          <Text style={{ color: C.textSoft, fontSize: 11, textAlign: "center", lineHeight: 19 }}>{success}</Text>
          <Button title="عرض طلباتي" onPress={() => router.replace("/(tabs)/orders")} />
        </Card>
      ) : lines.length === 0 ? (
        <EmptyState icon="cart-outline" title="السلة فارغة" subtitle="أضف خدمة أو منتجاً بسعر منشور من متجر حُلول." action={<Button title="استعراض المتجر" onPress={() => router.replace("/(tabs)/store")} />} />
      ) : (
        <>
          <SectionTitle title="مراجعة العناصر" />
          <View style={{ gap: 10 }}>
            {lines.map((line) => (
              <Card key={line.type + "-" + line.id} style={{ gap: 10 }}>
                <View style={{ flexDirection: "row-reverse", justifyContent: "space-between", gap: 8 }}>
                  <View style={{ flex: 1, gap: 4 }}>
                    <Text style={{ color: C.text, fontWeight: "800", fontSize: 13, textAlign: "right" }}>{line.name}</Text>
                    <Text style={{ color: C.muted, fontSize: 10, textAlign: "right" }}>{formatMoney(line.price, line.currency)} للوحدة</Text>
                  </View>
                  <Text style={{ color: C.primary, fontSize: 13, fontWeight: "900" }}>{formatMoney((line.price || 0) * line.quantity, line.currency)}</Text>
                </View>
                <View style={{ flexDirection: "row-reverse", alignItems: "center", justifyContent: "space-between" }}>
                  <View style={{ flexDirection: "row-reverse", alignItems: "center", gap: 12 }}>
                    <Button title="−" variant="secondary" onPress={() => setQuantity(line.id, line.type, line.quantity - 1)} style={{ width: 38, minHeight: 35, paddingHorizontal: 0 }} />
                    <Text style={{ color: C.text, fontSize: 13, fontWeight: "800" }}>{line.quantity}</Text>
                    <Button title="+" variant="secondary" onPress={() => setQuantity(line.id, line.type, line.quantity + 1)} style={{ width: 38, minHeight: 35, paddingHorizontal: 0 }} />
                  </View>
                  <Button title="إزالة" variant="danger" onPress={() => remove(line.id, line.type)} style={{ minHeight: 35 }} />
                </View>
              </Card>
            ))}
          </View>
          <Field label="ملاحظة للطلب (اختياري)" value={note} onChangeText={setNote} multiline placeholder="أي تفاصيل إضافية تريد إبلاغ فريق حُلول بها..." />
          <Card style={{ gap: 10 }}>
            <View style={{ flexDirection: "row-reverse", justifyContent: "space-between" }}>
              <Text style={{ color: C.textSoft, fontSize: 12 }}>المجموع التقديري</Text>
              <Text style={{ color: C.primary, fontWeight: "900", fontSize: 18 }}>{formatMoney(subtotal, "YER")}</Text>
            </View>
            <Text style={{ color: C.muted, textAlign: "right", fontSize: 10, lineHeight: 18 }}>
              المبلغ النهائي يخضع لمراجعة الفاتورة والضرائب أو الخصومات إن وجدت. إرسال الطلب لا يعني إتمام الدفع.
            </Text>
            {error ? <ErrorBox message={error} /> : null}
            <Button title={user ? "تأكيد وإرسال الطلب" : "سجّل الدخول لإرسال الطلب"} onPress={checkout} loading={busy} icon="checkmark-circle-outline" />
          </Card>
        </>
      )}
    </Screen>
  );
}
