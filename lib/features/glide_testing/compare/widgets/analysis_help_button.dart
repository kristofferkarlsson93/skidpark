import 'package:material_ui/material_ui.dart';

class AnalysisHelpButton extends StatelessWidget {
  final bool difference;
  const AnalysisHelpButton({super.key, required this.difference});
  @override
  Widget build(BuildContext context) {
    final title = difference
        ? 'Så läser du Fartskillnad'
        : 'Så läser du Åkprofil';
    return IconButton(
      tooltip: title,
      icon: const Icon(Icons.info_outline),
      onPressed: () => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          scrollable: true,
          content: difference
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Välj ett åk eller skidpar som referens. En kurva över noll visar högre fart än referensen. Under noll visar den lägre fart.',
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Hela sträckan',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const Text(
                      'Procenten gäller de meter där båda har fartvärden. I skidläge behöver alla valda åk på båda skidparen ha fartvärden. Jämnt betyder mindre än 0,05 km/h i skillnad.',
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Vid en punkt',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const Text(
                      'Dra reglaget för att läsa av skillnaden i km/h. Vid 40 m jämförs farten när varje åk har nått 40 beräknade meter. Appen räknar sträckan från åkets start med hjälp av fart och tid.',
                    ),
                  ],
                )
              : const Text(
                  'Grafen visar samma fartkurvor som i Översikt. Tryck på en fråga för att markera sträckan eller fartgränsen. Åken listas i ordning efter svaret på frågan.\n\nFartändringen mäts mellan de meterantal som står i frågan. För ett kort åk eller ett glapp i mätningen kan hela sträckan inte jämföras. Då visas ett streck.\n\nVälj Ändra sträcka för att flytta intervallets början och slut. Samma sträcka gäller alla valda åk. Du kan återställa det automatiska intervallet.\n\nÄndra fartgränsen med plus och minus. ”Minst” betyder att en del av åket saknar fartvärden. Den verkliga tiden över gränsen kan därför vara längre.\n\nI skidläge kan du öppna skidans medelvärde och se de enskilda åken.',
                ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Stäng'),
            ),
          ],
        ),
      ),
    );
  }
}
