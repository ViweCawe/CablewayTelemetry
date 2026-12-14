# Cableway dashboard

## Run in Visual Studio

1. Open **CablewayTelementryApp.slnx**. Build and publish **CablewayTelemetry.Database** to the SQL Server database used by the Ingestor. Publish again after updating the dashboard procedure.
2. Set the dashboard connection string and match each bay to its exact **dbo.ScaleFeed.FeedName**. These commands are for Git Bash from the solution folder and show the LocalDB configuration:

   ~~~bash
   dotnet user-secrets set --project CablewayTelemetry.Dashboard "ConnectionStrings:CablewayTelemetry" 'Server=(localdb)\MSSQLLocalDB;Database=CablewayTelemetaryDev;Integrated Security=True;Encrypt=True;TrustServerCertificate=True'
   dotnet user-secrets set --project CablewayTelemetry.Dashboard "Dashboard:Bay1FeedName" "Bay1"
   dotnet user-secrets set --project CablewayTelemetry.Dashboard "Dashboard:Bay2FeedName" "Bay 2"
   dotnet user-secrets set --project CablewayTelemetry.Dashboard "Dashboard:Bay3FeedName" "Bay 3"
   ~~~

   If the recorded feed is **Bay 1** with a space, use that exact name for **Dashboard:Bay1FeedName**.
3. Set **CablewayTelemetry.Dashboard** as the startup project, run the **http** profile, and open **http://localhost:5274**.
4. Keep one Ingestor process running per feed. Build the Ingestor before starting the three processes. Then use **dotnet run --no-build --project CablewayTelemetry.Ingestor** in three terminals, once per bay.

The cards show live people and weight for each scale. The comparison chart has **Weight** and **People** modes. Its x-axis uses the trip sequence for the current South African day. A point appears only when the named bay supplied a completed cabin total.

## How trips are counted

Bay 1 and Bay 2 are the two Lower bays going up. Bay 3 is the Top bay going down. A cableway movement can contain one Lower total and one Bay 3 total. The two Lower bays never pair with each other, and each total can be paired only once. Matching uses the indicator’s timestamps, with a default tolerance of **30 seconds**. The pairs preserve departure order and favour closer reports when both Lower bays are candidates.

A reported departure with a missing counterpart counts once and is marked as having one cabin report. A late matching total completes that trip. If a cabin reports an empty load, the chart shows its zero. Missing reports leave gaps in the plotted points.

Keep the three indicator clocks aligned. Set **Dashboard:PairingWindowSeconds** and restart the dashboard if the observed time difference between paired totals warrants changing the window.
