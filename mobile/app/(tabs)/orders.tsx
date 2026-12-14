import React, { useCallback, useEffect, useState } from "react";
import { Pressable, Text, View } from "react-native";
import { router, useFocusEffect } from "expo-router";
import { Ionicons } from "@expo/vector-icons";
import { C } from "../../constants/theme";
import { Button, Card, EmptyState, ErrorBox, LoadingState, Pill, Screen, SectionTitle, TopBar } from "../../components/ui";
import { fetchMyOrders, fetchMyQuoteRequests, fetchMySupportTickets, formatDate, formatMoney, priorityText, readableError, statusText } from "../../lib/api";
import { useAuth } from "../../providers/auth-provider";

export default function OrdersScreen() {
  const { user } = useAuth();
  const [orders, setOrders] = useState<any[]>([]);
  const [quotes, setQuotes] = useState<any[]>([]);
  const [tickets, setTickets] = useState<any[]>([]);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");
  const [mode, setMode] = useState<"orders" | "quotes" | "support">("orders");

  const load = useCallback(async () => {
    if (!user) { setOrders([]); setQuotes([]); setTickets([]); return; }
    setLoading(true); setError("");
    try {
      const [orderRows, quoteRows, ticketRows] = await Promise.all([
        fetchMyOrders(user.id),
        fetchMyQuoteRequests(user.id),
        fetchMySupportTickets(user.id)
      ]);
      setOrders(orderRows);
      setQuotes(quoteRows);
      setTickets(ticketRows);
    } catch (e) {
      setError(readableError(e));
    } finally { setLoading(false); }
  }, [user]);

  useFocusEffect(useCallback(() => { load(); }, [load]));

  if (!user) {
    return (
      <Screen scroll contentStyle={{ paddingHorizontal: 20, paddingTop: 13, paddingBottom: 30, gap: 18 }}>
        <TopBar title="طلباتي" subtitle="تابع الطلبات وعروض الأسعار" />
        <EmptyState icon="lock-closed-outline" title="سجّل الدخول لمتابعة طلباتك" subtitle="بعد تسجيل الدخول ستظهر طلباتك التجارية وفواتيرك وتحديثاتها." action={<Button title="تسجيل الدخول" onPress={() => router.push("/login")} />} />
      </Screen>
    );
  }

  return (
    <Screen scroll contentStyle={{ paddingHorizontal: 20, paddingTop: 13, paddingBottom: 30, gap: 15 }}>
      <TopBar title="طلباتي" subtitle="كل تعاملاتك مع حُلول في مكان واحد" />
      <View style={{ flexDirection: "row-reverse", gap: 8 }}>
        <Button title="طلبات الشراء" variant={mode === "orders" ? "primary" : "secondary"} onPress={() => setMode("orders")} style={{ flex: 1 }} />
        <Button title="عروض الأسعار" variant={mode === "quotes" ? "primary" : "secondary"} onPress={() => setMode("quotes")} style={{ flex: 1 }} />
        <Button title="الدعم الفني" variant={mode === "support" ? "primary" : "secondary"} onPress={() => setMode("support")} style={{ flex: 1 }} />
      </View>
      {loading ? <LoadingState label="جارٍ تحميل طلباتك..." /> : error ? <ErrorBox message={error} onRetry={load} /> : mode === "orders" ? (
        orders.length === 0 ? <EmptyState icon="receipt-outline" title="لا توجد طلبات شراء بعد" subtitle="يمكنك استعراض المتجر وإضافة الخدمات أو المنتجات ذات الأسعار المنشورة إلى سلة المشتريات." action={<Button title="استعراض المتجر" onPress={() => router.push("/(tabs)/store")} />} /> :
        <View style={{ gap: 11 }}>
          {orders.map((order) => (
            <Card key={order.id} style={{ gap: 10 }}>
              <View style={{ flexDirection: "row-reverse", justifyContent: "space-between", alignItems: "center" }}>
                <Text style={{ color: C.text, fontWeight: "900", fontSize: 14 }}>{order.order_number}</Text>
                <Pill tone={order.status === "completed" ? "success" : order.status === "cancelled" ? "danger" : "warning"}>{statusText(order.status)}</Pill>
              </View>
              <Text style={{ color: C.muted, fontSize: 10, textAlign: "right" }}>تاريخ الطلب: {formatDate(order.created_at)}</Text>
              <View style={{ gap: 7 }}>
                {(order.lines || []).map((line: any) => (
                  <View key={line.id} style={{ flexDirection: "row-reverse", justifyContent: "space-between", gap: 10 }}>
                    <Text style={{ color: C.textSoft, fontSize: 11, flex: 1, textAlign: "right" }}>{line.item_name_snapshot} × {line.quantity}</Text>
                    <Text style={{ color: C.text, fontSize: 11, fontWeight: "700" }}>{formatMoney(line.line_total, order.currency_code)}</Text>
                  </View>
                ))}
              </View>
              <View style={{ height: 1, backgroundColor: C.border }} />
              <View style={{ flexDirection: "row-reverse", justifyContent: "space-between", alignItems: "center" }}>
                <Text style={{ color: C.textSoft, fontSize: 11 }}>الإجمالي</Text>
                <Text style={{ color: C.primary, fontSize: 15, fontWeight: "900" }}>{formatMoney(order.total_amount, order.currency_code)}</Text>
              </View>
              {order.status === "pending_payment" ? <Text style={{ color: C.warning, fontSize: 10, textAlign: "right", lineHeight: 17 }}>تم استلام طلبك. الفاتورة حالياً مسودة وتحتاج إلى مراجعة وإصدار من فريق حُلول قبل إتمام السداد.</Text> : null}
              {order.customer_note ? <Text style={{ color: C.muted, fontSize: 10, textAlign: "right" }}>ملاحظتك: {order.customer_note}</Text> : null}
            </Card>
          ))}
        </View>
      ) : mode === "support" ? (
        tickets.length === 0 ? <EmptyState icon="headset-outline" title="لا توجد تذاكر دعم بعد" subtitle="يمكنك إنشاء تذكرة جديدة من الدعم الفني ومتابعة حالتها هنا." action={<Button title="فتح تذكرة دعم" onPress={() => router.push("/support")} />} /> :
        <View style={{ gap: 11 }}>
          {tickets.map((ticket) => (
            <Card key={ticket.id} style={{ gap: 9 }}>
              <View style={{ flexDirection: "row-reverse", justifyContent: "space-between", alignItems: "center" }}>
                <Text style={{ color: C.text, fontSize: 13, fontWeight: "900" }}>{ticket.reference}</Text>
                <Pill tone={ticket.status === "resolved" || ticket.status === "closed" ? "success" : "warning"}>{statusText(ticket.status)}</Pill>
              </View>
              <Text style={{ color: C.textSoft, fontSize: 12, textAlign: "right" }}>{ticket.subject}</Text>
              <Text style={{ color: C.muted, fontSize: 10, textAlign: "right" }}>التصنيف: {({ technical: "تقنية", account: "الحساب", billing: "الفواتير", other: "أخرى" } as Record<string, string>)[ticket.category] || ticket.category || "عام"} · الأولوية: {priorityText(ticket.priority)}</Text>
              <Text style={{ color: C.muted, fontSize: 10, textAlign: "right" }}>تاريخ الفتح: {formatDate(ticket.created_at)}</Text>
            </Card>
          ))}
          <Button title="إنشاء تذكرة جديدة" variant="secondary" onPress={() => router.push("/support")} />
        </View>
      ) : quotes.length === 0 ? (
        <EmptyState icon="document-text-outline" title="لا توجد طلبات تسعير بعد" subtitle="أرسل احتياجك إلى فريق المبيعات، وسنتابع معك الطلب من هنا." action={<Button title="طلب عرض سعر" onPress={() => router.push("/quote")} />} />
      ) : (
        <View style={{ gap: 11 }}>
          {quotes.map((quote) => (
            <Card key={quote.id} style={{ gap: 9 }}>
              <View style={{ flexDirection: "row-reverse", justifyContent: "space-between", alignItems: "center" }}>
                <Text style={{ color: C.text, fontSize: 13, fontWeight: "900" }}>{quote.reference_code}</Text>
                <Pill tone={quote.status === "accepted" ? "success" : quote.status === "rejected" ? "danger" : "warning"}>{statusText(quote.status)}</Pill>
              </View>
              <Text style={{ color: C.textSoft, fontSize: 11, textAlign: "right", lineHeight: 18 }}>{quote.description}</Text>
              <Text style={{ color: C.muted, fontSize: 10, textAlign: "right" }}>تاريخ الطلب: {formatDate(quote.created_at)} · الأولوية: {priorityText(quote.priority)}</Text>
              {quote.estimated_budget != null ? <Text style={{ color: C.primary, fontWeight: "800", fontSize: 12, textAlign: "right" }}>{formatMoney(quote.estimated_budget, quote.budget_currency)}</Text> : null}
            </Card>
          ))}
        </View>
      )}
    </Screen>
  );
}
