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

Use **Viewing date** for the board report and **Lower bay** and **Trip** to review a departure. Expand **Saved crossings and adjustments** to inspect the readings linked to the two cabin loads. The trip review reads the existing stored events, including multi-person crossings and manual adjustments. The final totals from the T records are used for reporting.

## How trips and board totals are counted

A confirmed swap in the control-room export counts as one observed cableway trip. The dashboard places the trip in the hour of the first recorded opposite dock.

Bay 1 and Bay 2 load reports supply the Lower passenger and weight totals. The dashboard matches Bay 3 load reports to the nearest eligible Lower report, with a default tolerance of **60 seconds**. Adjust **Dashboard:PairingWindowSeconds** if the difference between paired indicator timestamps warrants changing the window.

The weight and passenger cards use the available scale reports. **Average weight** divides recorded weight by recorded passengers. The grouped **Cabin totals by departure** chart shows the weight or people associated with reported loads.

In **Cabin totals by departure**, use **Hourly totals** to aggregate reported loads within the selected day. Choose a **Departure hour (SAST)** to restrict either view, and switch between **People** and **Weight (kg)**. Hourly figures use the Lower load-completion timestamp, and an asterisk marks an hourly subtotal with unavailable Down figures. Multiple plausible Bay 3 refreshes near a Lower completion leave the Down load unconfirmed. They do not add movements.

## Observe movements from the control-room CSV

Publish the database project and set the control-room export folder on the dashboard machine.

~~~powershell
dotnet user-secrets set --project CablewayTelemetry.Dashboard "ControlRoomCsv:Path" '\\control-room\exports'
~~~

The dashboard scans the folder at startup and every 30 seconds by default. Set **ControlRoomCsv:PollIntervalSeconds** to change the interval. The importer checks the newest eligible file first and picks up both updates to existing files and new daily files. It reads only files named **errprot_YYYY-MM-DD** or **errprot_YYYY-MM-DD.csv**, starting on **15 December 2026**. Rows dated before the start date are skipped even if they appear inside a later export. Set **ControlRoomCsv:StartDate** to change this cutoff. SQL stores unique combinations of timestamp and cabin positions across overlapping exports and restarts. **Observed trips per hour** shows the last folder check, the latest CSV position imported since startup and the confirmed control-room dock changes for the selected date. **Scale refreshes per hour** shows completed loads by scale refresh time.

The importer reads **fault_start** as a South African local timestamp. Set **ControlRoomCsv:TimestampColumn** to **fault_end** if the control room confirms that is when positions were recorded. The required position columns are **cabin1_pos_m** and **cabin2_pos_m**.

By default a dock requires one cabin from 1198.13 m up to 1200 m (exclusive) or in the 1201.xx m Top band, plus the other cabin between 0 and 5 m at Lower. Adjust **ControlRoomCsv:TopDockFirstBandMinMetres** if the Top docking band changes. Changing this setting also recalculates past observations. Set **ControlRoomCsv:LowerDockMaxMetres** if the Lower docking zone differs. Intermediate and repeated same-side readings do not change the last confirmed dock. Opposite readings at the same timestamp are skipped because their order is unknown.

**dbo.CabinPositionObservation** stores the paired CSV heights. **dbo.Cabin** maps CSV channels 1 and 2 to persistent cabin IDs and editable display names. **dbo.vwCabinPosition** exposes individual heights linked to those IDs. Publish seeds the two names and preserves any names you set later. The dashboard shows station assignments at the last confirmed dock as of the selected date.

For import diagnostics in Visual Studio, open **View > Output**, select **Debug** in **Show output from**, and search for **ControlRoomMonitor**. The log identifies zero matching exports, skipped CSV rows, failed reads, and batches submitted to SQL.
