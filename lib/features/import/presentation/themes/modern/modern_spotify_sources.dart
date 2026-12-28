/// The two ways to import: the data export and a public playlist link.
/// Owner: Modern theme.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/features/import/presentation/spotify_import_page_data.dart';
import 'package:aurora_music/features/import/presentation/themes/modern/modern_spotify_parts.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';

class ModernSpotifySources extends StatelessWidget {
  const ModernSpotifySources({
    super.key,
    required this.data,
    required this.fill,
    required this.byLink,
    required this.onMethod,
  });

  final SpotifyImportPageData data;

  /// Stretches the card to the height of its column.
  final bool fill;

  /// Shows the public link steps instead of the data export ones.
  final bool byLink;
  final ValueChanged<bool> onMethod;

  bool get _blocked => data.flow.busy || data.controller.spotifyMatching;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final card = Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        children: [
          ...(byLink ? _linkSteps(context, c) : _fileSteps(context, c)),
          ..._messages(c),
          if (byLink) ...[
            if (fill) const Spacer() else const SizedBox(height: 14),
            _privacy(c),
          ],
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
      children: [
        _tabs(context, c),
        const SizedBox(height: 10),
        if (fill)
          Expanded(
            child: SizedBox(width: double.infinity, child: card),
          )
        else
          SizedBox(width: double.infinity, child: card),
      ],
    );
  }

  Widget _tabs(BuildContext context, Cristal c) {
    Widget tab(String label, IconData icon, bool value) {
      final on = byLink == value;
      final color = on ? c.accentStrong : c.text2;
      return Semantics(
        selected: on,
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(15),
          onTap: () => onMethod(value),
          child: Container(
            height: modernSpotifyControlHeight(context, 34),
            padding: const EdgeInsets.symmetric(horizontal: 15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: on ? c.accent : Colors.transparent),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: color),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Cristal.ui(13, color: color),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.border),
      ),
      child: Wrap(
        spacing: 2,
        children: [
          tab('Archivo de datos', Icons.insert_drive_file_outlined, false),
          tab('Lista pública', Icons.link_rounded, true),
        ],
      ),
    );
  }

  Widget _heading(Cristal c, String title, String note) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    children: [
      Text(title, style: Cristal.ui(19, weight: 800, color: c.text)),
      Text(note, style: Cristal.ui(11.5, weight: 500, color: c.text2)),
    ],
  );

  Widget _step(
    Cristal c,
    int number,
    Widget title, {
    String? note,
    Widget? child,
  }) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: c.border),
          ),
          child: Text(
            '$number',
            style: Cristal.mono(
              12,
              weight: 700,
              color: c.text2,
              tracking: 0,
              height: 1,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              title,
              if (note != null) ...[
                const SizedBox(height: 2),
                Text(note, style: _note(c, 12)),
              ],
              if (child != null) ...[const SizedBox(height: 6), child],
            ],
          ),
        ),
      ],
    ),
  );

  static TextStyle _note(Cristal c, double size) =>
      Cristal.ui(size, weight: 500, color: c.text2, height: 1.35);

  static TextStyle _stepStyle(Cristal c) =>
      Cristal.ui(14, weight: 700, color: c.text, height: 1.35);

  Widget _title(Cristal c, String text) => Text(text, style: _stepStyle(c));

  /// Step 2 of the export names the file in a monospaced tag.
  Widget _fileNameTitle(Cristal c) => Text.rich(
    TextSpan(
      children: [
        const TextSpan(text: 'Buscá '),
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: c.border),
            ),
            child: Text(
              'YourLibrary.json',
              style: Cristal.mono(
                13,
                color: c.accentStrong,
                tracking: 0,
                height: 1.2,
              ),
            ),
          ),
        ),
        const TextSpan(text: ' dentro del ZIP.'),
      ],
    ),
    style: _stepStyle(c),
  );

  List<Widget> _fileSteps(BuildContext context, Cristal c) => [
    _heading(c, 'Tu paquete de datos', '3 pasos · ~5 días'),
    _step(
      c,
      1,
      _title(c, 'Abrí Spotify → Cuenta → Privacidad → Descargar tus datos.'),
      note:
          'Elegí el paquete estándar. Llega un correo con un ZIP cuando esté '
          'listo.',
    ),
    _step(
      c,
      2,
      _fileNameTitle(c),
      note:
          'Ahí están tus Me gusta. Con el ZIP completo también llegan tus '
          'listas.',
    ),
    _step(c, 3, _title(c, 'Elegilo acá.'), child: _drop(context, c)),
  ];

  Widget _drop(BuildContext context, Cristal c) => Semantics(
    button: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: _blocked ? null : data.flow.pickArchive,
      child: CustomPaint(
        painter: ModernDashedBorder(c.border),
        child: Container(
          constraints: const BoxConstraints(minHeight: 156),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.upload_rounded, size: 26, color: c.accentStrong),
              const SizedBox(height: 8),
              Text(
                'Elegí YourLibrary.json o el ZIP',
                textAlign: TextAlign.center,
                style: Cristal.ui(14, weight: 700, color: c.text, height: 1.3),
              ),
              const SizedBox(height: 8),
              Text(
                'Se lee en tu equipo. No se sube a ningún servidor.',
                textAlign: TextAlign.center,
                style: _note(c, 11.5),
              ),
              const SizedBox(height: 8),
              ModernSpotifyChip(
                label: data.flow.busy ? 'Importando…' : 'Elegir archivo',
                height: 30,
                onPressed: _blocked ? null : data.flow.pickArchive,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  List<Widget> _linkSteps(BuildContext context, Cristal c) {
    final info = data.flow.linkInfo;
    return [
      _heading(c, 'Una lista pública', '3 pasos · 2 minutos'),
      _step(
        c,
        1,
        _title(c, 'En Spotify, abrí Me gusta y copiá todo con Ctrl+A.'),
        note:
            'También sirve una lista propia con las canciones que querés '
            'traer.',
      ),
      _step(
        c,
        2,
        _title(c, 'Añadilas a una lista nueva y marcala como pública.'),
        note: 'En Spotify: ⋯ → Compartir → Copiar enlace de la lista.',
      ),
      _step(
        c,
        3,
        _title(c, 'Pegá el enlace acá.'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _field(context, c),
            const SizedBox(height: 6),
            Text(
              'Sólo leemos la lista. Si es privada, no podemos abrirla.',
              style: _note(c, 11.5),
            ),
            if (info != null) ...[
              const SizedBox(height: 10),
              ModernOutlineButton(
                key: const ValueKey('spotify-reimport'),
                label: 'Reimportar',
                icon: Icons.refresh_rounded,
                height: modernSpotifyControlHeight(context, 34),
                radius: 10,
                fontSize: 13,
                onPressed: data.flow.busy ? null : data.flow.reimport,
              ),
              const SizedBox(height: 6),
              Text(
                'Última lista: '
                '${info.name.isEmpty ? 'sin nombre' : info.name}. '
                'Reimportar solo añade las canciones nuevas.',
                style: Cristal.ui(12, color: c.text2),
              ),
            ],
          ],
        ),
      ),
    ];
  }

  Widget _field(BuildContext context, Cristal c) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: color),
    );
    return TextField(
      key: const ValueKey('spotify-import-link-field'),
      controller: data.flow.link,
      keyboardType: TextInputType.url,
      style: Cristal.ui(13.5, weight: 500, color: c.text),
      decoration: InputDecoration(
        isDense: true,
        filled: false,
        hintText: 'https://open.spotify.com/playlist/…',
        hintStyle: Cristal.ui(13.5, weight: 500, color: c.text3),
        prefixIcon: Icon(Icons.link_rounded, size: 16, color: c.text3),
        // The board puts the import button inside the field.
        suffixIcon: Padding(
          padding: const EdgeInsets.all(4),
          child: ModernOutlineButton(
            label: 'Importar',
            primary: true,
            foreground: c.accentStrong,
            height: modernSpotifyControlHeight(context, 38),
            radius: 11,
            fontSize: 13,
            padding: 14,
            onPressed: _blocked ? null : data.flow.importLink,
          ),
        ),
        suffixIconConstraints: const BoxConstraints(minHeight: 46),
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        enabledBorder: border(c.border),
        focusedBorder: border(c.accent),
      ),
      onSubmitted: (_) => data.flow.importLink(),
    );
  }

  List<Widget> _messages(Cristal c) {
    final notice = data.flow.notice;
    final error = data.controller.error;
    return [
      if (notice != null) ...[
        const SizedBox(height: 12),
        Text(notice, style: _note(c, 13).copyWith(color: c.text)),
      ],
      if (error != null) ...[
        const SizedBox(height: 12),
        Text(error, style: Cristal.ui(13, color: c.like)),
      ],
    ];
  }

  Widget _privacy(Cristal c) => Container(
    padding: const EdgeInsets.only(top: 10),
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: c.border)),
    ),
    child: Row(
      children: [
        Icon(Icons.verified_user_outlined, size: 16, color: c.signal),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'No pedimos usuario ni contraseña. Sólo el enlace público.',
            style: Cristal.ui(12, color: c.text2),
          ),
        ),
      ],
    ),
  );
}
