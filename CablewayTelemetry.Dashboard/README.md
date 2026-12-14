# Cableway dashboard

## First run on Windows

1. Open **CablewayTelementryApp.slnx** in Visual Studio. Build and publish **CablewayTelemetry.Database** to the SQL Server database where the Ingestor saves raw frames. The dashboard uses the new **dbo.spScaleDashboard_Get** procedure.
2. In SSMS, check the two feed names to show on the dashboard:

   ~~~sql
   SELECT FeedName, HostAddress, TcpPort
   FROM dbo.ScaleFeed
   ORDER BY FeedName;
   ~~~

   Choose one authoritative detail feed with crossing events and trip totals for each station. The names in the next step must match **FeedName** in that database.
3. From the repository root in Git Bash, set the dashboard’s development settings. This example uses the same LocalDB database name as the collector. Replace the server or database if yours differs, and change the two feed names to your own values.

   ~~~bash
   dotnet user-secrets set --project CablewayTelemetry.Dashboard "ConnectionStrings:CablewayTelemetry" 'Server=(localdb)\MSSQLLocalDB;Database=CablewayTelemetaryDev;Integrated Security=True;Encrypt=True;TrustServerCertificate=True'
   dotnet user-secrets set --project CablewayTelemetry.Dashboard "Dashboard:TopFeedName" "Top"
   dotnet user-secrets set --project CablewayTelemetry.Dashboard "Dashboard:LowerFeedName" "Lower"
   ~~~

   The certificate setting above is for the local development instance.
4. Start **CablewayTelemetry.Dashboard** in Visual Studio with the **http** profile, or run the command below. Open **http://localhost:5274**.

   ~~~bash
   dotnet run --project CablewayTelemetry.Dashboard --launch-profile http
   ~~~

5. Keep an Ingestor running for each displayed feed. Each Ingestor process collects one feed. You can run two instances in separate terminals and choose a different feed name in each, using the same database as the dashboard.

   ~~~bash
   dotnet run --project CablewayTelemetry.Ingestor
   ~~~

A crossing or manual adjustment updates the people and weight shown for its station. A completed load updates the station’s last departure and the hourly chart. The chart shows the current South African day.

## How the live dashboard works

The TCP collectors write to SQL Server. The dashboard reads both stations through one parameterized Dapper call per second, shared by all open browser tabs. When those results change, Blazor sends the browser an update through its existing SignalR connection. The dashboard keeps the last successful snapshot visible if a database read fails.

The dashboard reads completed loads from both configured feeds in indicator time order. It matches one Top total with one Lower total within **30 seconds** and assigns the earlier timestamp to the trip. One available total still counts as a movement. A matching total received later joins that movement. An empty cabin with a zero total also pairs normally. The chart notes movements for which only one cabin reported.

Keep both indicator clocks aligned. If paired totals consistently arrive more than 30 seconds apart according to their indicator timestamps, set **Dashboard:PairingWindowSeconds** in development settings and restart the dashboard. Clock drift or a window large enough to overlap separate departures can affect the estimate.
