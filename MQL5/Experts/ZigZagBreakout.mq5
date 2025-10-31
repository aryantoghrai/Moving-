//+------------------------------------------------------------------+
//|                                             ZigZagBreakout.mq5 |
//|                                  Copyright 2024, Parsa Ghadimi |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024, Parsa Ghadimi"
#property link      "https://www.mql5.com"
#property version   "1.00"

#include <Trade/Trade.mqh>

//--- ZigZag input parameters
input int InpZigZagDepth = 12;      // Depth
input int InpZigZagDeviation = 5;   // Deviation
input int InpZigZagBackstep = 3;    // Backstep

//--- Lot size
input double InpLotSize = 0.01;

//--- Global variables
CTrade trade;
int    zigzag_handle;

//--- Buffers for ZigZag data
double zigzag_buffer[];

//--- To store the price level of the last trade signal
double last_high_breakout_level = 0;
double last_low_breakout_level = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
//--- Initialize ZigZag indicator
   zigzag_handle = iCustom(_Symbol, _Period, "Examples\\ZigZag", InpZigZagDepth, InpZigZagDeviation, InpZigZagBackstep);
   if(zigzag_handle == INVALID_HANDLE)
     {
      Print("Error initializing ZigZag indicator");
      return(INIT_FAILED);
     }

//--- Set ZigZag buffer as series
   ArraySetAsSeries(zigzag_buffer, true);

   return(INIT_SUCCEEDED);
}
//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
//--- Expert deinitialization code will go here
}
//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
//--- Copy ZigZag data
   if(CopyBuffer(zigzag_handle, 0, 0, 100, zigzag_buffer) <= 0)
     {
      Print("Error copying ZigZag buffer");
      return;
     }

//--- Find the two most recent ZigZag points to identify the last high and low
   double last_zz_value = 0;
   double prev_zz_value = 0;

   for(int i = 1; i < 100; i++) // Start from 1 because bar 0 is the current, forming bar
     {
      if(zigzag_buffer[i] > 0)
        {
         if(last_zz_value == 0)
           {
            last_zz_value = zigzag_buffer[i];
           }
         else
           {
            prev_zz_value = zigzag_buffer[i];
            break; // Found the two most recent ones
           }
        }
     }

//--- Determine which is high and which is low
   if(last_zz_value == 0 || prev_zz_value == 0)
      return; // Not enough ZigZag points yet

   double last_high = (last_zz_value > prev_zz_value) ? last_zz_value : prev_zz_value;
   double last_low = (last_zz_value < prev_zz_value) ? last_zz_value : prev_zz_value;

//--- Get current prices
   MqlTick current_tick;
   if(!SymbolInfoTick(_Symbol, current_tick))
      return;

   double ask = current_tick.ask;
   double bid = current_tick.bid;

//--- Check for trading conditions only if no position is open
   if(PositionSelect(_Symbol) == false)
     {
      //--- BUY condition: Price breaks above last ZigZag high
      if(ask > last_high && last_high > last_high_breakout_level)
        {
         //--- Get entry candle info for Stop Loss
         MqlRates rates[1];
         if(CopyRates(_Symbol, _Period, 0, 1, rates) > 0)
           {
            double stop_loss = rates[0].low;
            //--- Open BUY position
            if(trade.Buy(InpLotSize, _Symbol, ask, stop_loss, 0, "ZigZag Breakout Buy"))
              {
               last_high_breakout_level = last_high; // Store the level to prevent re-trading
               last_low_breakout_level = last_low;    // Also update the low level
              }
           }
        }

      //--- SELL condition: Price breaks below last ZigZag low
      else if(bid < last_low && (last_low_breakout_level == 0 || last_low < last_low_breakout_level))
        {
         //--- Get entry candle info for Stop Loss
         MqlRates rates[1];
         if(CopyRates(_Symbol, _Period, 0, 1, rates) > 0)
           {
            double stop_loss = rates[0].high;
            //--- Open SELL position
            if(trade.Sell(InpLotSize, _Symbol, bid, stop_loss, 0, "ZigZag Breakout Sell"))
              {
               last_low_breakout_level = last_low; // Store the level to prevent re-trading
               last_high_breakout_level = last_high; // Also update the high level
              }
           }
        }
     }
}
//+------------------------------------------------------------------+
