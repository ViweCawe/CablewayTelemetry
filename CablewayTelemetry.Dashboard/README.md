# Cableway dashboard

## Run in Visual Studio

1. Open **CablewayTelementryApp.slnx**. Build and publish **CablewayTelemetry.Database** to the SQL Server database used by the Ingestor. Publish again after updating the dashboard procedure.
2. Set the dashboard connection string and match each bay to its exact **dbo.ScaleFeed.FeedName**. These commands are for Git Bash from the solution folder and show the LocalDB configuration:

   ~~~bash
   dotnet user-secrets set --project CablewayTelemetry.Dashboard "ConnectionStrings:CablewayTelemetry" 'Server=(localdb)\MSSQLLocalDB;Database=CablewayTelemetaryDev;Integrated Security=True;Encrypt=True;TrustServerCertificate=True'
   dotnet user-secrets set --project CablewayTelemetry.Dashboard "Dashboard:Bay1FeedName" "Bay 1"
   dotnet user-secrets set --project CablewayTelemetry.Dashboard "Dashboard:Bay2FeedName" "Bay 2"
   dotnet user-secrets set --project CablewayTelemetry.Dashboard "Dashboard:Bay3FeedName" "Bay 3: TS"
   ~~~

   Set these values again if existing user secrets still use old feed names. Use **Bay 3: TS** when starting the Bay 3 Ingestor.
3. Stop any Ingestor consoles that were started separately. In Visual Studio’s startup dropdown, select **Cableway - All Bays + Dashboard** and press **F5**. The dashboard opens at **http://localhost:5274** and one Ingestor console starts all three collectors using the same User Secrets as the dashboard.
4. Stop the Visual Studio debugging session before rebuilding either project. For a single-feed troubleshooting run, select the Ingestor’s **Single feed** profile.

The cards show load summaries for each bay, including remaining people, last weight, and last admission or adjustment. The displayed load rating is 5,525 kg. The passenger limit comes from the B/T records when available and uses 65 for older records without that limit. The dashboard looks for each configured feed name, then accepts a space-insensitive match when there is exactly one candidate. If a card says **Feed not registered**, check the displayed name against **dbo.ScaleFeed** in the dashboard's database.

Use **Viewing date** to review another South African day and **Trip** to view the latest or a previous movement. **Load activity** displays the latest 18 start/refresh events on that date. An older inferred start is labelled **Load start** until its saved B frame is replayed. The comparison chart has **Weight** and **People** modes. Its x-axis uses the trip sequence for the current South African day. A point appears only when the named bay supplied a completed cabin total.

## How trips are counted

Bay 1 and Bay 2 are the two Lower bays going up. Bay 3 is the Top bay going down. A cableway movement can contain one Lower total and one Bay 3 total. The two Lower bays never pair with each other, and each total can be paired only once. Matching uses the indicator’s timestamps, with a default tolerance of **30 seconds**. The pairs preserve departure order and favour closer reports when both Lower bays are candidates.

A reported departure with a missing counterpart counts once and is marked as having one cabin report. A late matching total completes that trip. If a cabin reports an empty load, the chart shows its zero. Missing reports leave gaps in the plotted points.

Keep the three indicator clocks aligned. Set **Dashboard:PairingWindowSeconds** and restart the dashboard if the observed time difference between paired totals warrants changing the window.

The hourly chart combines Bay 1 and Bay 2 as **Up** and uses Bay 3 as **Down**. Each directional report is counted at its own indicator time. The **Movements** series counts a matched Up and Down departure once, using the earlier timestamp.
