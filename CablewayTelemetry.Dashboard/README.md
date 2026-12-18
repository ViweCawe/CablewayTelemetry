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

Bay 1 and Bay 2 are the Lower bays going up. Bay 3 is the Top bay going down. Each completed Lower load counts as one Up, one Down and one cableway movement. Two Bay 1 departures and three Bay 2 departures therefore give five of each movement count. This includes empty cabins.

A Bay 3 total augments the movement with its load figures. The dashboard uses a one-to-one timestamp match to the Lower totals, with a default tolerance of **60 seconds**. An unmatched Bay 3 refresh alone does not increment movements. When no Bay 3 load total matches, the Down movement still counts and its load is shown as unavailable. A reported empty load is shown as zero.

The daily and trip weight and passenger totals add the reported cabin totals. **Average weight** divides the total recorded weight by total recorded passengers and includes any manual adjustments in the final totals. The board summary shows how many movements are missing the Down load total. The grouped **Cabin totals by departure** chart compares Up and Down on the same movement using weight or people, with the active Bay 1 or Bay 2 labelled.

The movement count uses completed Lower records as its dispatch signal. Keep indicator clocks aligned for matching. Set **Dashboard:PairingWindowSeconds** and restart if the difference between paired indicator timestamps warrants changing the window.

In **Cabin totals by departure**, use **Hourly totals** to aggregate reported loads within the selected day. Choose a **Departure hour (SAST)** to restrict either view, and switch between **People** and **Weight (kg)**. Hourly figures use the Lower load-completion timestamp, and an asterisk marks an hourly subtotal with unavailable Down figures. Multiple plausible Bay 3 refreshes near a Lower completion leave the Down load unconfirmed. They do not add movements.

## Observe movements from the control-room CSV

Publish the database project and set the control-room export folder on the dashboard machine.

~~~powershell
dotnet user-secrets set --project CablewayTelemetry.Dashboard "ControlRoomCsv:Path" '\\control-room\exports'
~~~

The dashboard scans the folder at startup and every three minutes. It reads only files named **errprot_YYYY-MM-DD** or **errprot_YYYY-MM-DD.csv**, starting on **15 December 2026**. New daily files are picked up automatically. Rows dated before the start date are skipped even if they appear inside a later export. Set **ControlRoomCsv:StartDate** to change this cutoff. The importer supports overlapping and replacement exports. SQL stores unique combinations of timestamp and cabin positions across restarts. The section **Observed trips per hour** uses the selected date and the first recorded opposite dock. The scale-based charts continue to display their own totals.

The importer reads **fault_start** as a South African local timestamp. Set **ControlRoomCsv:TimestampColumn** to **fault_end** if the control room confirms that is when positions were recorded. The required position columns are **cabin1_pos_m** and **cabin2_pos_m**.

By default a dock requires one cabin from 1198.47 m up to 1200 m (exclusive) or in the 1201.xx m Top band, plus the other cabin between 0 and 5 m at Lower. Adjust **ControlRoomCsv:TopDockFirstBandMinMetres** if the Top docking band changes. Changing this setting also recalculates past observations. Set **ControlRoomCsv:LowerDockMaxMetres** if the Lower docking zone differs. Intermediate and repeated same-side readings do not change the last confirmed dock. Opposite readings at the same timestamp are skipped because their order is unknown.

**dbo.CabinPositionObservation** stores the paired CSV heights. **dbo.Cabin** maps CSV channels 1 and 2 to persistent cabin IDs and editable display names. **dbo.vwCabinPosition** exposes individual heights linked to those IDs. Publish seeds the two names and preserves any names you set later. The dashboard shows station assignments at the last confirmed dock as of the selected date.
