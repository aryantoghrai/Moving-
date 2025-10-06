//+------------------------------------------------------------------+
//|                                     PreviousCandleBreakout.mq5 |
//|                                  Copyright 2025, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property description "Trades on previous candle breakouts within a specific time window."

//--- include libraries
#include <Trade/Trade.mqh>

//--- input parameters
input int      StartHour         = 13;    // Trading start hour
input int      StartMinute       = 30;    // Trading start minute
input int      EndHour           = 14;    // Trading end hour
input int      EndMinute         = 30;    // Trading end minute
input double   RiskPercent       = 1.0;   // Risk per trade in percent of balance
input int      StopLossPoints    = 170;   // Stop Loss in points
input double   TP_Ratio          = 3.0;   // Take Profit ratio (e.g., 3.0 for 1:3)
input double   RiskFree_Ratio    = 2.0;   // Risk-Free ratio (e.g., 2.0 for 1:2)
input int      MaxDailyTrades    = 3;     // Maximum number of trades per day
input ulong    MagicNumber       = 12345; // EA Magic Number

//--- global variables
CTrade   trade;
int      tradesToday = 0;
datetime tradeDay;

//--- state variables for breakout logic
double   breakoutHigh = 0;
double   breakoutLow = 0;
datetime breakoutCandleTime; // To identify when to set new levels

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   //--- Initialize trade object
   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetMarginMode();
   //--- Set the date for daily trade counter
   tradeDay = TimeCurrent();
   return(INIT_SUCCEEDED);
}
//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
//---
}

//+------------------------------------------------------------------+
//| Manages open positions for risk-free (break-even)                |
//+------------------------------------------------------------------+
void ManageOpenPositions()
{
    // We only manage one position at a time as per the EA logic
    if(PositionSelect(_Symbol))
    {
        // Check if the position belongs to this EA
        if(PositionGetInteger(POSITION_MAGIC) != MagicNumber)
            return;

        long   type         = PositionGetInteger(POSITION_TYPE);
        double openPrice    = PositionGetDouble(POSITION_PRICE_OPEN);
        double currentSL    = PositionGetDouble(POSITION_SL);

        // If SL is already at break-even, no need to do anything
        if(currentSL == openPrice)
            return;

        double currentPrice = (type == POSITION_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
        double profitPoints = 0;

        if(type == POSITION_TYPE_BUY)
        {
            profitPoints = (currentPrice - openPrice) / _Point;
        }
        else // POSITION_TYPE_SELL
        {
            profitPoints = (openPrice - currentPrice) / _Point;
        }

        // Check if profit has reached the risk-free level
        if (profitPoints >= StopLossPoints * RiskFree_Ratio)
        {
            // Move SL to break-even
            if (trade.PositionModify(_Symbol, openPrice, PositionGetDouble(POSITION_TP)))
            {
                Print("Position #", PositionGetInteger(POSITION_TICKET), " moved to Break-Even.");
            }
            else
            {
                Print("Error modifying position to Break-Even: ", GetLastError(), " | Retcode: ", trade.ResultRetcode());
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
    //--- First, manage any open positions
    ManageOpenPositions();

    //--- Get current time
    MqlDateTime now;
    TimeCurrent(now);
    bool isTradingHours = (now.hour > StartHour || (now.hour == StartHour && now.min >= StartMinute)) &&
                          (now.hour < EndHour   || (now.hour == EndHour   && now.min <= EndMinute));

    //--- Reset daily counter and breakout levels on a new day
    if (TimeDay(now) != TimeDay(tradeDay))
    {
        tradesToday = 0;
        tradeDay = TimeCurrent();
        breakoutHigh = 0;
        breakoutLow = 0;
    }

    //--- If not in trading time, do nothing and reset levels for the next session
    if (!isTradingHours)
    {
        if (breakoutHigh != 0 || breakoutLow != 0)
        {
            breakoutHigh = 0;
            breakoutLow = 0;
            Print("Trading hours ended. Breakout levels reset.");
        }
        return;
    }

    //--- If we are in trading hours, check for trading conditions
    if (tradesToday >= MaxDailyTrades || PositionsTotal() > 0)
    {
        return; // Daily limit reached or a position is already open
    }

    //--- Set/Update Breakout Levels based on the most recent previous candle
    datetime prevCandleTime = iTime(_Symbol, _Period, 1);
    if(prevCandleTime > breakoutCandleTime)
    {
        MqlRates rates[];
        if (CopyRates(_Symbol, _Period, 1, 1, rates) == 1)
        {
            breakoutHigh = rates[0].high;
            breakoutLow = rates[0].low;
            breakoutCandleTime = rates[0].time;
            Print("New Candle. Levels set from candle @ ", TimeToString(breakoutCandleTime), ". High: ", breakoutHigh, ", Low: ", breakoutLow);
        }
        else
        {
            Print("Could not get previous candle data to set breakout levels.");
            return;
        }
    }

    //--- If levels are not set for any reason, wait for the next tick
    if(breakoutHigh == 0) return;

    //--- Get current prices and the open of the current bar
    double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    double currentOpen = iOpen(_Symbol, _Period, 0);

    //--- Buy Signal: Price must start below the level and cross it
    if (ask > breakoutHigh && currentOpen <= breakoutHigh)
    {
        double sl = ask - StopLossPoints * _Point;
        double tp = ask + StopLossPoints * TP_Ratio * _Point;
        double lots = CalculateLotSize(RiskPercent, StopLossPoints);
        if (lots > 0)
        {
            if(trade.Buy(lots, _Symbol, ask, sl, tp, "Buy on breakout"))
            {
                if(trade.ResultRetcode() == TRADE_RETCODE_DONE || trade.ResultRetcode() == TRADE_RETCODE_PLACED)
                {
                    tradesToday++;
                    Print("Buy order placed. Trades today: ", tradesToday);
                    breakoutHigh = 0; // Invalidate levels to prevent re-entry
                }
            }
        }
    }
    //--- Sell Signal: Price must start above the level and cross it
    else if (bid < breakoutLow && currentOpen >= breakoutLow)
    {
        double sl = bid + StopLossPoints * _Point;
        double tp = bid - StopLossPoints * TP_Ratio * _Point;
        double lots = CalculateLotSize(RiskPercent, StopLossPoints);
        if (lots > 0)
        {
            if(trade.Sell(lots, _Symbol, bid, sl, tp, "Sell on breakout"))
            {
                if(trade.ResultRetcode() == TRADE_RETCODE_DONE || trade.ResultRetcode() == TRADE_RETCODE_PLACED)
                {
                    tradesToday++;
                    Print("Sell order placed. Trades today: ", tradesToday);
                    breakoutLow = 0; // Invalidate levels to prevent re-entry
                }
            }
        }
    }
}
//+------------------------------------------------------------------+
//| Calculate Lot Size based on risk percentage and stop loss        |
//+------------------------------------------------------------------+
double CalculateLotSize(double riskPercent, double stopLossPoints)
{
    double accountBalance = AccountInfoDouble(ACCOUNT_BALANCE);
    double riskAmount = accountBalance * (riskPercent / 100.0);

    // Calculate the potential loss for one lot
    double lossPerLot;
    MqlTick tick;
    SymbolInfoTick(_Symbol, tick);

    // We calculate the loss for a sell trade to be conservative with spread
    if (!OrderCalcProfit(ORDER_TYPE_SELL, _Symbol, 1.0, tick.bid, tick.bid + stopLossPoints * _Point, lossPerLot))
    {
        Print("OrderCalcProfit failed for lot size calculation. Error: ", GetLastError());
        return 0.0;
    }
    lossPerLot = fabs(lossPerLot); // Loss is negative, we need its absolute value

    if (lossPerLot <= 0)
    {
        Print("Calculated loss per lot is zero or negative. Cannot calculate lot size.");
        return 0.0;
    }

    double lotSize = riskAmount / lossPerLot;

    // Normalize and clamp the lot size according to symbol rules
    double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
    double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
    double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

    lotSize = floor(lotSize / lotStep) * lotStep;

    if (lotSize < minLot) lotSize = 0; // If calculated lot is less than minimum, do not trade
    if (lotSize > maxLot) lotSize = maxLot;

    if(lotSize < minLot)
    {
       Print("Calculated lot size (", lotSize, ") is less than the minimum required (", minLot, "). No trade will be placed.");
       return 0.0;
    }

    return lotSize;
}
//+------------------------------------------------------------------+