//+------------------------------------------------------------------+
//| SMC サインツール（学習用）MT5 版                                     |
//| 動画「SMC手法完全マスター」の手順（流れ → 待つ場所 → 入る合図 →     |
//| 損切り・利確）をチャートに表示するインジケーターです。               |
//| 自動売買はしません。サインは「検討する候補」です。                   |
//+------------------------------------------------------------------+
#property copyright   "SMC Sign Tool (learning use)"
#property version     "1.00"
#property description "SMC の流れ・待つ場所・買い/売り候補を表示（自動売買はしません）"
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   2
#property indicator_label1  "買い候補"
#property indicator_type1   DRAW_ARROW
#property indicator_color1  clrSeaGreen
#property indicator_width1  2
#property indicator_label2  "売り候補"
#property indicator_type2   DRAW_ARROW
#property indicator_color2  clrTomato
#property indicator_width2  2

enum ENUM_TP_MODE
  {
   TP_SWING = 0, // 前の高値・安値
   TP_FIXED = 1  // 固定リスクリワード
  };

//--- ① 流れ
input int          InpSwing       = 5;        // 高値・安値の判定に使う左右の本数
input bool         InpShowStruct  = true;     // BOS / CHoCH を表示
//--- ② 待つ場所
input double       InpMomMult     = 2.0;      // 勢いの足：直前3本の実体の何倍以上
input bool         InpUseFVG      = true;     // FVG（値段の空白）も待つ場所に使う
input int          InpExpiry      = 200;      // ゾーンを残す本数
input int          InpConfirmWin  = 50;       // この本数以内に同じ向きのBOS/CHoCHが出たら有効
//--- ③ 入る合図と損切り・利確
input bool         InpUseLG       = true;     // 流動性グラブのサインも出す
input ENUM_TP_MODE InpTPMode      = TP_SWING; // 利確の決め方
input double       InpFixedRR     = 3.0;      // 固定リスクリワード（1 : この数）
input double       InpMinRR       = 2.0;      // リスクリワードがこれ未満ならサインを出さない
input bool         InpShowLevels  = true;     // 損切り・利確の線を表示
//--- 表示・通知
input int          InpMaxBars     = 3000;     // 過去何本分まで表示するか
input bool         InpAlert       = true;     // 候補が出たらポップアップで知らせる
input bool         InpPush        = false;    // 候補が出たらスマホのMT5アプリに通知する
input color        InpColUp       = clrSeaGreen;       // 上向きの色
input color        InpColDn       = clrTomato;         // 下向きの色
input color        InpColDemand   = C'190,230,222';    // 待つ場所（買い）の色
input color        InpColSupply   = C'248,212,200';    // 待つ場所（売り）の色
input color        InpColPending  = C'222,222,222';    // 確認前の帯の色

#define PREFIX "SMCSign_"

struct Zone
  {
   int      dir;     // 1 = 買いを考える場所, -1 = 売りを考える場所
   double   top;
   double   bot;
   int      born;    // 作られた足の番号
   bool     conf;    // 同じ向きの BOS/CHoCH で確認済み
   bool     used;    // もうサインに使った
   string   name;    // 描画オブジェクト名
  };

double   BufBuy[];
double   BufSell[];

//--- 状態（古い足から順に1本ずつ更新する）
Zone     g_z[];
int      g_zn = 0;
double   g_lastSH, g_lastSL;
int      g_lastSHi, g_lastSLi;
bool     g_shBroken, g_slBroken;
int      g_trend;
double   g_atr;
int      g_done;        // ここまでの足は処理済み
long     g_obj;         // オブジェクト名の連番
bool     g_live;        // 過去分の処理が終わった（ここから先は通知する）
string   g_lastSignal;

//+------------------------------------------------------------------+
int OnInit()
  {
   SetIndexBuffer(0, BufBuy, INDICATOR_DATA);
   SetIndexBuffer(1, BufSell, INDICATOR_DATA);
   ArraySetAsSeries(BufBuy, false);
   ArraySetAsSeries(BufSell, false);
   PlotIndexSetInteger(0, PLOT_ARROW, 233);
   PlotIndexSetInteger(1, PLOT_ARROW, 234);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "SMC Sign");
   ResetState();
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0, PREFIX);
   Comment("");
  }

void ResetState()
  {
   ObjectsDeleteAll(0, PREFIX);
   ArrayResize(g_z, 0);
   g_zn = 0;
   g_lastSH = 0; g_lastSL = 0;
   g_lastSHi = -1; g_lastSLi = -1;
   g_shBroken = true; g_slBroken = true;
   g_trend = 0;
   g_atr = 0;
   g_done = -1;
   g_obj = 0;
   g_live = false;
   g_lastSignal = "まだありません";
  }

string NewName(string kind)
  {
   g_obj++;
   return(PREFIX + kind + "_" + IntegerToString(g_obj));
  }

//--- 描画の部品
void DrawRect(string name, datetime t1, double p1, datetime t2, double p2, color c)
  {
   ObjectCreate(0, name, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, name, OBJPROP_COLOR, c);
   ObjectSetInteger(0, name, OBJPROP_FILL, true);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
  }

void DrawLine(datetime t1, double p1, datetime t2, double p2, color c, ENUM_LINE_STYLE st)
  {
   string name = NewName("ln");
   ObjectCreate(0, name, OBJ_TREND, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, name, OBJPROP_COLOR, c);
   ObjectSetInteger(0, name, OBJPROP_STYLE, st);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
  }

void DrawText(datetime t, double p, string text, color c, ENUM_ANCHOR_POINT anchor)
  {
   string name = NewName("tx");
   ObjectCreate(0, name, OBJ_TEXT, 0, t, p);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, "Meiryo UI");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, name, OBJPROP_COLOR, c);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, anchor);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
  }

//--- ゾーンの追加・削除
void AddZone(int dir, datetime left, double top, double bot, int born, datetime right)
  {
   ArrayResize(g_z, g_zn + 1, 64);
   g_z[g_zn].dir  = dir;
   g_z[g_zn].top  = top;
   g_z[g_zn].bot  = bot;
   g_z[g_zn].born = born;
   g_z[g_zn].conf = false;
   g_z[g_zn].used = false;
   g_z[g_zn].name = NewName("zone");
   DrawRect(g_z[g_zn].name, left, top, right, bot, InpColPending);
   g_zn++;
  }

void RemoveZone(int k)
  {
   for(int j = k; j < g_zn - 1; j++)
     {
      g_z[j].dir  = g_z[j + 1].dir;
      g_z[j].top  = g_z[j + 1].top;
      g_z[j].bot  = g_z[j + 1].bot;
      g_z[j].born = g_z[j + 1].born;
      g_z[j].conf = g_z[j + 1].conf;
      g_z[j].used = g_z[j + 1].used;
      g_z[j].name = g_z[j + 1].name;
     }
   g_zn--;
   ArrayResize(g_z, g_zn, 64);
  }

void ConfirmZones(int dir, int t)
  {
   for(int j = 0; j < g_zn; j++)
     {
      if(g_z[j].dir == dir && !g_z[j].conf && t - g_z[j].born <= InpConfirmWin)
        {
         g_z[j].conf = true;
         ObjectSetInteger(0, g_z[j].name, OBJPROP_COLOR, dir == 1 ? InpColDemand : InpColSupply);
        }
     }
  }

double Target(int dir, double entry, double risk, double buf)
  {
   if(InpTPMode == TP_SWING)
     {
      if(dir == 1 && g_lastSHi >= 0 && g_lastSH > entry)
         return(g_lastSH - buf);
      if(dir == -1 && g_lastSLi >= 0 && g_lastSL < entry)
         return(g_lastSL + buf);
     }
   return(entry + dir * risk * InpFixedRR);
  }

//--- 確定した足 t を1本処理する
void ProcessBar(const int t,
                const datetime &time[], const double &open[], const double &high[],
                const double &low[], const double &close[])
  {
   BufBuy[t]  = EMPTY_VALUE;
   BufSell[t] = EMPTY_VALUE;

   //--- ATR（14本・ワイルダー方式）
   double tr = high[t] - low[t];
   if(t > 0)
      tr = MathMax(tr, MathMax(MathAbs(high[t] - close[t - 1]), MathAbs(low[t] - close[t - 1])));
   g_atr = (g_atr == 0) ? tr : (g_atr * 13.0 + tr) / 14.0;

   int L = InpSwing;
   if(t < 2 * L + 5)
      return;
   int ps = PeriodSeconds();

   //--- ① 高値・安値（左右 L 本で一番高い・安い足。t の時点で確定する）
   int p = t - L;
   bool isPH = true, isPL = true;
   for(int k = p - L; k <= p + L; k++)
     {
      if(k == p) continue;
      if(k < p ? high[k] >= high[p] : high[k] > high[p]) isPH = false;
      if(k < p ? low[k] <= low[p]  : low[k] < low[p])   isPL = false;
     }
   if(isPH) { g_lastSH = high[p]; g_lastSHi = p; g_shBroken = false; }
   if(isPL) { g_lastSL = low[p];  g_lastSLi = p; g_slBroken = false; }

   //--- 終値で抜けたときだけ「抜けた」と数える
   bool brkUp = (g_lastSHi >= 0 && !g_shBroken && close[t] > g_lastSH);
   bool brkDn = (g_lastSLi >= 0 && !g_slBroken && close[t] < g_lastSL);
   if(brkUp)
     {
      if(InpShowStruct)
        {
         DrawLine(time[g_lastSHi], g_lastSH, time[t], g_lastSH, InpColUp, STYLE_DASH);
         DrawText(time[(g_lastSHi + t) / 2], g_lastSH, g_trend == 1 ? "BOS" : "CHoCH", InpColUp, ANCHOR_LOWER);
        }
      g_shBroken = true;
      g_trend = 1;
      ConfirmZones(1, t);
     }
   if(brkDn)
     {
      if(InpShowStruct)
        {
         DrawLine(time[g_lastSLi], g_lastSL, time[t], g_lastSL, InpColDn, STYLE_DASH);
         DrawText(time[(g_lastSLi + t) / 2], g_lastSL, g_trend == -1 ? "BOS" : "CHoCH", InpColDn, ANCHOR_UPPER);
        }
      g_slBroken = true;
      g_trend = -1;
      ConfirmZones(-1, t);
     }

   //--- ② 勢いの足 → その1本前の足をヒゲ込みで囲む
   double body0 = MathAbs(close[t] - open[t]);
   double prevMax = MathMax(MathAbs(close[t-1] - open[t-1]), MathMax(MathAbs(close[t-2] - open[t-2]), MathAbs(close[t-3] - open[t-3])));
   if(prevMax > 0 && body0 >= InpMomMult * prevMax)
      AddZone(close[t] > open[t] ? 1 : -1, time[t - 1], high[t - 1], low[t - 1], t, time[t] + 5 * ps);

   //--- FVG：勢いの足（1本前）の前後の足の間に残った隙間
   if(InpUseFVG)
     {
      double body1 = MathAbs(close[t-1] - open[t-1]);
      double prevMax1 = MathMax(MathAbs(close[t-2] - open[t-2]), MathMax(MathAbs(close[t-3] - open[t-3]), MathAbs(close[t-4] - open[t-4])));
      if(prevMax1 > 0 && body1 >= InpMomMult * prevMax1)
        {
         if(close[t-1] > open[t-1] && low[t] > high[t-2])
            AddZone(1, time[t - 2], low[t], high[t - 2], t, time[t] + 5 * ps);
         if(close[t-1] < open[t-1] && high[t] < low[t-2])
            AddZone(-1, time[t - 2], low[t - 2], high[t], t, time[t] + 5 * ps);
        }
     }

   //--- 終値で突き抜けた・古くなったゾーンは消す（描いた帯はその場で止める）
   for(int j = g_zn - 1; j >= 0; j--)
     {
      bool dead = (t - g_z[j].born > InpExpiry)
                  || (g_z[j].dir == 1  && close[t] < g_z[j].bot)
                  || (g_z[j].dir == -1 && close[t] > g_z[j].top);
      if(dead)
        {
         ObjectSetInteger(0, g_z[j].name, OBJPROP_TIME, 1, time[t]);
         RemoveZone(j);
        }
     }

   //--- ③ 入る合図：ゾーンに触れて、外側で陽線（売りは陰線）が確定
   double buf = 0.1 * g_atr;
   int    sig = 0;
   bool   isLG = false;
   double e = 0, sl = 0, tp = 0;
   for(int j = 0; j < g_zn && sig == 0; j++)
     {
      if(g_z[j].used || !g_z[j].conf || g_z[j].born == t)
         continue;
      if(g_z[j].dir == 1 && g_trend == 1 && low[t] <= g_z[j].top && close[t] > g_z[j].top && close[t] > open[t])
        {
         g_z[j].used = true;
         double ee = close[t];
         double ss = MathMin(g_z[j].bot, low[t]) - buf;
         double risk = ee - ss;
         double tt = Target(1, ee, risk, buf);
         if(risk > 0 && (tt - ee) / risk >= InpMinRR)
           { sig = 1; e = ee; sl = ss; tp = tt; }
        }
      else if(g_z[j].dir == -1 && g_trend == -1 && high[t] >= g_z[j].bot && close[t] < g_z[j].bot && close[t] < open[t])
        {
         g_z[j].used = true;
         double ee = close[t];
         double ss = MathMax(g_z[j].top, high[t]) + buf;
         double risk = ss - ee;
         double tt = Target(-1, ee, risk, buf);
         if(risk > 0 && (ee - tt) / risk >= InpMinRR)
           { sig = -1; e = ee; sl = ss; tp = tt; }
        }
     }

   //--- 流動性グラブ：直近の安値（高値）をヒゲで抜けて、終値で戻った足
   if(InpUseLG && sig == 0)
     {
      if(g_lastSLi >= 0 && !g_slBroken && low[t] < g_lastSL && close[t] > g_lastSL)
        {
         sig = 1; isLG = true;
         e = close[t]; sl = low[t] - buf; tp = e + (e - sl) * 2.0;
         g_slBroken = true;
        }
      else if(g_lastSHi >= 0 && !g_shBroken && high[t] > g_lastSH && close[t] < g_lastSH)
        {
         sig = -1; isLG = true;
         e = close[t]; sl = high[t] + buf; tp = e - (sl - e) * 2.0;
         g_shBroken = true;
        }
     }

   if(sig == 0)
      return;

   double rr = MathAbs(tp - e) / MathAbs(e - sl);
   string kind = (sig == 1 ? "買い候補" : "売り候補");
   if(isLG) kind += "（グラブ）";
   string text = kind + " RR1:" + DoubleToString(rr, 1);
   if(sig == 1)
     {
      BufBuy[t] = low[t] - buf;
      DrawText(time[t], low[t] - 2 * buf, text, InpColUp, ANCHOR_UPPER);
     }
   else
     {
      BufSell[t] = high[t] + buf;
      DrawText(time[t], high[t] + 2 * buf, text, InpColDn, ANCHOR_LOWER);
     }
   if(InpShowLevels)
     {
      datetime t2 = time[t] + 20 * ps;
      DrawLine(time[t], e,  t2, e,  clrGray,  STYLE_SOLID);
      DrawLine(time[t], sl, t2, sl, InpColDn, STYLE_DOT);
      DrawLine(time[t], tp, t2, tp, InpColUp, STYLE_DOT);
     }

   g_lastSignal = TimeToString(time[t], TIME_DATE | TIME_MINUTES) + " " + text;
   if(g_live)
     {
      string msg = "SMC " + kind + " " + _Symbol + " " + EnumToString((ENUM_TIMEFRAMES)_Period)
                   + " 入る " + DoubleToString(e, _Digits)
                   + " / 損切り " + DoubleToString(sl, _Digits)
                   + " / 利確 " + DoubleToString(tp, _Digits);
      if(InpAlert) Alert(msg);
      if(InpPush)  SendNotification(msg);
     }
  }

//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
  {
   ArraySetAsSeries(time, false);
   ArraySetAsSeries(open, false);
   ArraySetAsSeries(high, false);
   ArraySetAsSeries(low, false);
   ArraySetAsSeries(close, false);

   if(rates_total < 50)
      return(0);

   //--- 初回・履歴の読み直し時は最初からやり直す
   if(prev_calculated == 0)
     {
      ResetState();
      ArrayInitialize(BufBuy, EMPTY_VALUE);
      ArrayInitialize(BufSell, EMPTY_VALUE);
     }

   int start = MathMax(0, rates_total - 1 - InpMaxBars);
   if(g_done < start - 1)
      g_done = start - 1;
   if(g_done == start - 1 && start > 0)
     {
      //--- 表示範囲より前の足は ATR を温めるためだけに使う
      for(int i = MathMax(1, start - 100); i < start; i++)
        {
         double tr = MathMax(high[i] - low[i], MathMax(MathAbs(high[i] - close[i - 1]), MathAbs(low[i] - close[i - 1])));
         g_atr = (g_atr == 0) ? tr : (g_atr * 13.0 + tr) / 14.0;
        }
     }

   //--- 確定した足（最新の1本は除く）だけを順に処理する
   int lastClosed = rates_total - 2;
   for(int t = g_done + 1; t <= lastClosed; t++)
     {
      if(t >= start)
         ProcessBar(t, time, open, high, low, close);
      g_done = t;
     }
   BufBuy[rates_total - 1]  = EMPTY_VALUE;
   BufSell[rates_total - 1] = EMPTY_VALUE;
   g_live = true;

   //--- 生きているゾーンの右端を今の足まで伸ばす
   datetime right = time[rates_total - 1] + 5 * PeriodSeconds();
   for(int j = 0; j < g_zn; j++)
      ObjectSetInteger(0, g_z[j].name, OBJPROP_TIME, 1, right);

   //--- 左上の表示
   int nConf = 0;
   for(int j = 0; j < g_zn; j++)
      if(g_z[j].conf && !g_z[j].used)
         nConf++;
   Comment("SMC サインツール（学習用）\n",
           "今の流れ：", (g_trend == 1 ? "上昇" : g_trend == -1 ? "下降" : "不明"), "\n",
           "待つ場所：", nConf, " か所\n",
           "最後の候補：", g_lastSignal, "\n",
           "※サインは候補です。最後は自分で判断してください");

   return(rates_total);
  }
//+------------------------------------------------------------------+
